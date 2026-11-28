/*
 * Xbox Game runtime Library
 *  authtest: offline checks for src/Auth (no network, no account).
 *  Prints ok/FAILED per check; the exit code is the number of failures.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include <windows.h>
#include <bcrypt.h>
#include <wincrypt.h>
#include <private/logging.h>
#include <xgameerr.h>

#include "../src/Auth/AccountStore.h"
#include "../src/Auth/GameConfig.h"
#include "../src/Auth/ProofKey.h"
#include "../src/Auth/RelyingParty.h"
#include "../src/Auth/SignInDialog.h"
#include "../src/Auth/TokenCache.h"
#include "../src/Auth/XblAuth.h"
#include "../src/Auth/XblSignature.h"

#include <atomic>
#include <cstdio>
#include <string>
#include <thread>
#include <vector>

#include "../src/private.h" // XUser's interface (x_user) and XAsync, for the XUser checks

static int failures = 0;

static void check( bool passed, const char *name )
{
    printf( "%s %s\n", passed ? "ok    " : "FAILED", name );
    if ( !passed ) ++failures;
}

static std::vector<uint8_t> Bytes( std::string_view s ) { return { s.begin(), s.end() }; }

static std::vector<uint8_t> Base64Decode( const std::string &text )
{
    DWORD size = 0;
    if ( !CryptStringToBinaryA( text.c_str(), (DWORD)text.size(), CRYPT_STRING_BASE64, nullptr, &size, nullptr, nullptr ) ) return {};
    std::vector<uint8_t> out( size );
    if ( !CryptStringToBinaryA( text.c_str(), (DWORD)text.size(), CRYPT_STRING_BASE64, out.data(), &size, nullptr, nullptr ) ) return {};
    out.resize( size );
    return out;
}

static bool Verifies( const std::vector<uint8_t> &publicBlob, std::span<const uint8_t> data, const std::array<uint8_t, 64> &rs )
{
    BCRYPT_ALG_HANDLE ecdsa = nullptr, sha = nullptr;
    BCRYPT_KEY_HANDLE key = nullptr;
    uint8_t hash[32];
    bool ok = !BCryptOpenAlgorithmProvider( &ecdsa, BCRYPT_ECDSA_P256_ALGORITHM, nullptr, 0 ) &&
              !BCryptOpenAlgorithmProvider( &sha, BCRYPT_SHA256_ALGORITHM, nullptr, 0 ) &&
              !BCryptImportKeyPair( ecdsa, nullptr, BCRYPT_ECCPUBLIC_BLOB, &key, (PUCHAR)publicBlob.data(), (ULONG)publicBlob.size(), 0 ) &&
              !BCryptHash( sha, nullptr, 0, (PUCHAR)data.data(), (ULONG)data.size(), hash, sizeof( hash ) ) &&
              !BCryptVerifySignature( key, nullptr, hash, sizeof( hash ), (PUCHAR)rs.data(), (ULONG)rs.size(), 0 );
    if ( key ) BCryptDestroyKey( key );
    if ( sha ) BCryptCloseAlgorithmProvider( sha, 0 );
    if ( ecdsa ) BCryptCloseAlgorithmProvider( ecdsa, 0 );
    return ok;
}

static size_t JsonStringLength( const std::string &json, const std::string &field )
{
    auto at = json.find( "\"" + field + "\":\"" );
    if ( at == std::string::npos ) return 0;
    at += field.size() + 4;
    auto end = json.find( '"', at );
    return end == std::string::npos ? 0 : end - at;
}

static std::wstring MakeTempDir()
{
    WCHAR base[MAX_PATH];
    GetTempPathW( MAX_PATH, base );
    std::wstring dir = std::wstring( base ) + L"authtest-" + std::to_wstring( GetCurrentProcessId() ) + L"\\";
    CreateDirectoryW( dir.c_str(), nullptr );
    return dir;
}

static void RemoveTempDir( const std::wstring &dir )
{
    WIN32_FIND_DATAW found;
    HANDLE find = FindFirstFileW( ( dir + L"*" ).c_str(), &found );
    if ( find != INVALID_HANDLE_VALUE )
    {
        do
            if ( !( found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ) ) DeleteFileW( ( dir + found.cFileName ).c_str() );
        while ( FindNextFileW( find, &found ) );
        FindClose( find );
    }
    RemoveDirectoryW( dir.c_str() );
}

static void TestSignature()
{
    auto body = Bytes( "abc" );
    auto payload = XblSignaturePayload( 0x01D9000000000001ULL, "POST", "/path?q=1", "XBL3.0 x=1;t", body, 8192 );
    std::vector<uint8_t> expected = { 0, 0, 0, 1, 0, 0x01, 0xD9, 0, 0, 0, 0, 0, 1, 0 };
    for ( std::string_view part : { "POST", "/path?q=1", "XBL3.0 x=1;t", "abc" } )
    {
        expected.insert( expected.end(), part.begin(), part.end() );
        expected.push_back( 0 );
    }
    check( payload == expected, "signature_payload_layout" );

    // native5 DeviceAuth_SignRequest upper-cases the method.
    check( XblSignaturePayload( 1, "post", "/", "", {}, 8192 ) == XblSignaturePayload( 1, "POST", "/", "", {}, 8192 ),
           "signature_method_uppercased" );

    std::vector<uint8_t> big( 9000, 'b' );
    auto truncated = XblSignaturePayload( 1, "POST", "/", "", big, 8192 );
    size_t fixed = 4 + 1 + 8 + 1 + 4 + 1 + 1 + 1 + 0 + 1;
    check( truncated.size() == fixed + 8192 + 1 && truncated.back() == 0 && truncated[truncated.size() - 2] == 'b',
           "signature_body_truncates" );

    std::array<uint8_t, 64> rs;
    for ( size_t i = 0; i < rs.size(); ++i ) rs[i] = (uint8_t)i;
    auto header = Base64Decode( XblSignatureHeader( 0x01D9000000000001ULL, rs ) );
    check( header.size() == 4 + 8 + 64 && header[0] == 0 && header[1] == 0 && header[2] == 0 && header[3] == 1 &&
               header[4] == 0x01 && header[5] == 0xD9 && header[11] == 1 && std::equal( rs.begin(), rs.end(), header.begin() + 12 ),
           "signature_header_shape" );
}

static void TestProofKey( const std::wstring &dir )
{
    ProofKey key;
    std::array<uint8_t, 64> rs{};
    auto data = Bytes( "proof-of-possession" );
    bool ok = SUCCEEDED( ProofKey::Create( key ) ) && SUCCEEDED( key.Sign( data, rs ) ) && Verifies( key.PublicBlob(), data, rs );

    std::wstring path = dir + L"proofkey.bin";
    ProofKey loaded;
    std::array<uint8_t, 64> rs2{};
    ok = ok && SUCCEEDED( key.Save( path ) ) && SUCCEEDED( ProofKey::Load( path, loaded ) ) &&
         SUCCEEDED( loaded.Sign( data, rs2 ) ) && Verifies( key.PublicBlob(), data, rs2 );

    std::string jwk = key.JwkJson();
    ok = ok && jwk.find( "\"crv\":\"P-256\"" ) != std::string::npos && JsonStringLength( jwk, "x" ) == 43 &&
         JsonStringLength( jwk, "y" ) == 43 && jwk == loaded.JwkJson();
    check( ok, "proofkey_roundtrip_and_verifies" );

    ProofKey missing;
    check( FAILED( ProofKey::Load( dir + L"no-such-key.bin", missing ) ), "proofkey_load_missing_fails" );
}

static void TestGameConfig()
{
    static const char xml[] =
        "<?xml version=\"1.0\" encoding=\"utf-8\"?>\r\n"
        "<Game configVersion=\"1\">\r\n"
        "  <Identity Name=\"Microsoft.MinecraftUWP\" Publisher=\"CN=Microsoft\" Version=\"1.0.0.0\"/>\r\n"
        "  <MSAAppId>ABC</MSAAppId>\r\n"
        "  <TitleId>123</TitleId>\r\n"
        "</Game>\r\n";
    GameConfig config;
    check( ParseGameConfig( xml, config ) && config.msaAppId == L"ABC" && config.titleId == L"123", "game_config_parse" );

    GameConfig beside = LoadGameConfigBesideExe(); // build/bin has no MicrosoftGame.config
    check( beside.msaAppId == L"0000000040159362" && beside.titleId == L"35760C07", "game_config_falls_back_to_minecraft" );

    GameConfig partial;
    check( !ParseGameConfig( "<Game><TitleId>123</TitleId></Game>", partial ), "game_config_missing_msaappid_is_rejected" );
}

static void TestRelyingParties()
{
    const std::string xboxLive( XboxLiveRelyingParty );
    const std::string licensing = "http://licensing.xboxlive.com";
    const std::string playfab = "https://b980a380.minecraft.playfabapi.com/";
    const std::string multiplayer = "https://multiplayer.minecraft.net/";
    const std::string realms = "https://pocket.realms.minecraft.net/";
    struct Case { const char *name, *url; const std::string &rp; } cases[] = {
        { "unknown_host_gets_default_rp", "https://example.invalid/x", xboxLive },
        { "social_gets_default_rp", "https://social.xboxlive.com/users/me/people", xboxLive },
        { "collections_mp_gets_licensing_rp", "https://collections.mp.microsoft.com/v8.0/collections/b2bQuery", licensing },
        { "purchase_mp_gets_licensing_rp", "https://purchase.mp.microsoft.com/v7.0/users/me/orders", licensing },
        { "displaycatalog_mp_gets_licensing_rp", "https://displaycatalog.mp.microsoft.com/v7.0/products", licensing },
        { "inventory_gets_licensing_rp", "https://inventory.xboxlive.com/users/me/inventory", licensing },
        { "licensing_gets_licensing_rp", "https://licensing.xboxlive.com/v1/x", licensing },
        { "playfab_subdomain_gets_playfab_rp", "https://20ca2.playfabapi.com/Client/LoginWithXbox", playfab },
        { "playfab_lookalike_gets_default_rp", "https://playfabapi.com.example.invalid/", xboxLive },
        { "multiplayer_gets_multiplayer_rp", "https://multiplayer.minecraft.net/authentication", multiplayer },
        { "multiplayer_subdomain_gets_multiplayer_rp", "https://client.multiplayer.minecraft.net/x", multiplayer },
        { "realms_gets_realms_rp", "https://pocket.realms.minecraft.net/worlds", realms },
        { "realms_frontend_gets_realms_rp", "https://bedrock.frontend.realms.minecraft-services.net/worlds", realms },
        { "realms_frontendlegacy_gets_realms_rp", "https://bedrock.frontendlegacy.realms.minecraft-services.net/x", realms },
        { "realms_is_exact_host", "https://eu.pocket.realms.minecraft.net/worlds", xboxLive },
        { "host_case_port_and_userinfo_ignored", "https://u@Pocket.Realms.Minecraft.NET:443/worlds?x=1", realms },
        { "achievements_gets_default_rp", "https://achievements.xboxlive.com/users/xuid(1)/achievements", xboxLive },
    };
    for ( const auto &c : cases ) check( RelyingPartyForUrl( c.url ) == c.rp, c.name );

    check( IsAchievementsUrl( "https://achievements.xboxlive.com/users/xuid(1)/achievements" ) &&
               !IsAchievementsUrl( "https://x.achievements.xboxlive.com/" ) && !IsAchievementsUrl( "https://social.xboxlive.com/" ),
           "achievements_url_is_exact_host" );
}

static CachedToken Token( const char *value, uint64_t expires ) { return { value, "uhs", "2535", "Steve", expires }; }

static constexpr uint64_t Minute = 60ULL * 10000000ULL;

static void TestTokenCache()
{
    {
        TokenCache cache;
        std::atomic<int> fetches = 0;
        std::vector<std::string> got( 8 );
        std::vector<HRESULT> results( 8, E_FAIL );
        std::vector<std::thread> threads;
        for ( int i = 0; i < 8; ++i )
            threads.emplace_back( [&, i] {
                CachedToken out;
                results[i] = cache.Get( "https://pocket.realms.minecraft.net/", [&]( CachedToken &t ) {
                    ++fetches;
                    Sleep( 200 );
                    t = Token( "fresh", FiletimeNow() + 60 * Minute );
                    return S_OK;
                }, out );
                got[i] = out.token;
            } );
        for ( auto &t : threads ) t.join();
        bool same = true;
        for ( int i = 0; i < 8; ++i ) same = same && results[i] == S_OK && got[i] == "fresh";
        check( fetches == 1 && same, "token_cache_fetches_once_under_contention" );
    }
    {
        TokenCache cache;
        cache.Put( "rp", Token( "cached", FiletimeNow() + 3 * Minute ) );
        int fetches = 0;
        CachedToken out;
        HRESULT hr = cache.Get( "rp", [&]( CachedToken & ) { ++fetches; return E_FAIL; }, out );
        check( hr == S_OK && out.token == "cached" && fetches == 1, "token_cache_serves_cached_on_fetch_failure" );
    }
    {
        TokenCache cache;
        cache.Put( "rp", Token( "old", FiletimeNow() - Minute ) );
        CachedToken out;
        HRESULT hr = cache.Get( "rp", []( CachedToken & ) { return E_FAIL; }, out );
        check( hr == E_FAIL, "token_cache_expired_returns_error" );
    }
    {
        // A token in its last 5 minutes but still valid: a request behind an in-flight fetch gets it at once.
        TokenCache cache;
        cache.Put( "rp", Token( "cached", FiletimeNow() + 3 * Minute ) );
        std::atomic<bool> started = false;
        std::thread slow( [&] {
            CachedToken out;
            cache.Get( "rp", [&]( CachedToken &t ) {
                started = true;
                Sleep( 1500 );
                t = Token( "fresh", FiletimeNow() + 60 * Minute );
                return S_OK;
            }, out );
        } );
        while ( !started ) Sleep( 5 );
        int fetches = 0;
        CachedToken out;
        DWORD begin = GetTickCount();
        HRESULT hr = cache.Get( "rp", [&]( CachedToken & ) { ++fetches; return E_FAIL; }, out );
        DWORD waited = GetTickCount() - begin;
        slow.join();
        check( hr == S_OK && out.token == "cached" && fetches == 0 && waited < 500, "token_cache_valid_token_does_not_wait_for_fetch" );
    }
    {
        TokenCache cache;
        cache.Put( "rp", Token( "good", FiletimeNow() + 30 * Minute ) );
        int fetches = 0;
        CachedToken out;
        HRESULT hr = cache.Get( "rp", [&]( CachedToken & ) { ++fetches; return E_FAIL; }, out );
        check( hr == S_OK && out.token == "good" && fetches == 0, "token_cache_valid_token_skips_fetch" );
    }
}

static void TestAccountStore( const std::wstring &dir )
{
    AccountStore store( dir );
    SavedAccount account;
    check( store.Load( account ) == E_GAMEUSER_NO_DEFAULT_USER, "missing_account_file_is_signed_out" );

    SavedAccount saved{ "M.C5_BAY.0.U.-refresh\"with\\escapes!$", dir + L"proofkey.bin" };
    SavedAccount loaded;
    check( SUCCEEDED( store.Save( saved ) ) && SUCCEEDED( store.Load( loaded ) ) &&
               loaded.msaRefreshToken == saved.msaRefreshToken && loaded.proofKeyPath == saved.proofKeyPath,
           "account_save_load_roundtrip" );

    std::string corrupt = "{\"msaRefresh";
    WriteFileReplacing( store.FilePath(), std::span( (const uint8_t *)corrupt.data(), corrupt.size() ) );
    check( store.Load( account ) == E_GAMEUSER_NO_DEFAULT_USER, "corrupt_account_file_is_signed_out" );

    check( SUCCEEDED( store.Clear() ) && store.Load( account ) == E_GAMEUSER_NO_DEFAULT_USER, "clear_signs_out" );
}

// Canned responses in the shapes bol/auth.py reads; no real tokens.
static void TestXblAuth( const std::wstring &dir )
{
    {
        DeviceCode code{};
        uint64_t before = FiletimeNow();
        bool ok = ParseDeviceCodeResponse( R"({"user_code":"ABCD-EFGH","device_code":"DAQAB-canned","verification_uri":)"
                                           R"("https://www.microsoft.com/link","expires_in":900,"interval":5,"message":"m"})",
                                           code );
        check( ok && code.userCode == "ABCD-EFGH" && code.deviceCode == "DAQAB-canned" &&
                   code.verificationUri == "https://www.microsoft.com/link" && code.intervalSec == 5 &&
                   code.expiresFiletime >= before + 900 * 10000000ULL && code.expiresFiletime < before + 901 * 10000000ULL,
               "device_code_response_parsed" );
        DeviceCode bare{};
        check( ParseDeviceCodeResponse( R"({"user_code":"X","device_code":"Y","interval":0})", bare ) &&
                   bare.verificationUri == "https://www.microsoft.com/link" && bare.intervalSec == 5,
               "device_code_response_defaults" );
        DeviceCode refused{};
        check( !ParseDeviceCodeResponse( R"({"error":"invalid_client","error_description":"d"})", refused ),
               "device_code_error_rejected" );
    }
    {
        std::string refresh = "keep", access = "keep";
        bool slow = false;
        bool pending = ParseMsaTokenResponse( R"({"error":"authorization_pending"})", refresh, access, &slow ) == E_PENDING && !slow;
        bool slowed = ParseMsaTokenResponse( R"({"error":"slow_down"})", refresh, access, &slow ) == E_PENDING && slow;
        bool declined = ParseMsaTokenResponse( R"({"error":"authorization_declined"})", refresh, access, nullptr ) == E_ABORT;
        bool expired = ParseMsaTokenResponse( R"({"error":"expired_token"})", refresh, access, nullptr ) == E_ABORT;
        bool refused = ParseMsaTokenResponse( R"({"error":"invalid_grant"})", refresh, access, nullptr ) == E_ACCESSDENIED;
        check( pending && slowed && declined && expired && refused && refresh == "keep" && access == "keep", "msa_token_errors" );
        HRESULT hr = ParseMsaTokenResponse( R"({"token_type":"bearer","expires_in":86400,"scope":"service::user.auth.xboxlive.com::MBI_SSL",)"
                                            R"("access_token":"EwA-canned","refresh_token":"M.C-canned","user_id":"u"})",
                                            refresh, access, nullptr );
        check( hr == S_OK && refresh == "M.C-canned" && access == "EwA-canned", "msa_token_success" );
    }
    {
        CachedToken xsts{};
        bool ok = ParseXstsResponse( R"({"IssueInstant":"2026-11-27T10:00:00.1234567Z","NotAfter":"2026-11-28T02:03:04.5Z",)"
                                     R"("Token":"eyJ.canned","DisplayClaims":{"xui":[{"gtg":"Canned Tag","xid":"2535400000000000",)"
                                     R"("uhs":"1234567890123456789","agg":"Adult","usr":"","utr":"","prv":"184 185"}]}})",
                                     xsts );
        uint64_t whole = 0;
        check( ok && ParseIsoTime( "2026-11-28T02:03:04Z", whole ) && xsts.token == "eyJ.canned" && xsts.gamertag == "Canned Tag" &&
                   xsts.xuid == "2535400000000000" && xsts.userHash == "1234567890123456789" && xsts.expiresFiletime == whole + 5000000,
               "xsts_response_parsed" );
        CachedToken sisu{};
        ok = ParseXstsResponse( R"({"DeviceToken":"dt","TitleToken":{"Token":"tt","NotAfter":"2026-11-28T00:00:00Z"},)"
                                R"("UserToken":{"Token":"ut","NotAfter":"2026-11-28T00:00:00Z"},"AuthorizationToken":{"DisplayClaims":)"
                                R"({"xui":[{"gtg":"Café 😀","xid":"1","uhs":"2","mgt":"Café"}]},)"
                                R"("IssueInstant":"2026-11-27T10:00:00Z","NotAfter":"2026-11-27T14:00:00Z","Token":"auth"},)"
                                R"("WebPage":"https://sisu.xboxlive.com/client/v1/x","Sandbox":"RETAIL","UseModernGamertag":true})",
                                sisu, true );
        check( ok && sisu.token == "auth" && sisu.gamertag == "Caf\xc3\xa9 \xf0\x9f\x98\x80" && sisu.xuid == "1" && sisu.userHash == "2" &&
                   FormatIsoTime( sisu.expiresFiletime ) == "2026-11-27T14:00:00Z",
               "sisu_response_parsed" );
        CachedToken device{};
        ok = ParseXstsResponse( R"({"IssueInstant":"2026-11-27T10:00:00Z","NotAfter":"2026-12-11T10:00:00Z","Token":"dt",)"
                                R"("DisplayClaims":{"xdi":{"did":"F000","dcs":"0"}}})",
                                device );
        CachedToken bad{};
        check( ok && device.token == "dt" && device.xuid.empty() &&
                   !ParseXstsResponse( R"({"Token":"x"})", bad ) && !ParseXstsResponse( R"({"Token":"x","NotAfter":"2026)", bad ) &&
                   !ParseXstsResponse( R"({"Token":"x","NotAfter":"2026-11-27T14:00:00Z"})", bad, true ),
               "device_and_bad_responses" );
    }
    {
        uint64_t ft = 0;
        check( ParseIsoTime( "2026-11-28T02:03:04Z", ft ) && FormatIsoTime( ft ) == "2026-11-28T02:03:04Z" &&
                   !ParseIsoTime( "2026-11-28T02:03:04+01:00", ft ),
               "iso_time_roundtrip" );
    }
    {
        std::string jwk = R"({"kty":"EC"})", device = "dt", user = "ut";
        check( DeviceTokenBody( "{id}", jwk ) ==
                   R"({"RelyingParty":"http://auth.xboxlive.com","TokenType":"JWT","Properties":{"AuthMethod":"ProofOfPossession",)"
                   R"("Id":"{id}","DeviceType":"Win32","Version":"10.0.22631","ProofKey":{"kty":"EC"}}})",
               "device_token_body_verbatim" );
        check( UserTokenBody( "at" ) == R"({"RelyingParty":"http://auth.xboxlive.com","TokenType":"JWT","Properties":{"AuthMethod":"RPS",)"
                                        R"("SiteName":"user.auth.xboxlive.com","RpsTicket":"t=at"}})",
               "user_token_body_verbatim" );
        check( XstsBody( "http://xboxlive.com", user, nullptr, nullptr ) ==
                       R"({"RelyingParty":"http://xboxlive.com","TokenType":"JWT","Properties":{"SandboxId":"RETAIL","UserTokens":["ut"]}})" &&
                   XstsBody( "rp", user, &device, &jwk ) ==
                       R"({"RelyingParty":"rp","TokenType":"JWT","Properties":{"SandboxId":"RETAIL","UserTokens":["ut"],)"
                       R"("DeviceToken":"dt","ProofKey":{"kty":"EC"}}})",
               "xsts_body_verbatim" );
        check( SisuBody( "at", device, "https://pocket.realms.minecraft.net/", jwk ) ==
                   R"({"AccessToken":"t=at","AppId":"0000000048183522","deviceToken":"dt","Sandbox":"RETAIL","UseModernGamertag":true,)"
                   R"("SiteName":"user.auth.xboxlive.com","RelyingParty":"https://pocket.realms.minecraft.net/","OfferTermsAcceptance":true,)"
                   R"("AcceptOffers":true,"ProofKey":{"kty":"EC"}})",
               "sisu_body_verbatim" );
    }
    {
        check( HttpLogLine( L"https://login.live.com/oauth20_token.srf?code=SECRET#frag", 400 ) == "login.live.com/oauth20_token.srf -> 400" &&
                   HttpLogLine( L"https://user:pw@sisu.xboxlive.com/authorize", 200 ) == "sisu.xboxlive.com/authorize -> 200",
               "http_log_line_has_no_query_or_userinfo" );
        // Refused locally (nothing listens on port 9): a transport failure, no status. Its WARN line must show only
        // "127.0.0.1:9/never -> 0" style text, never the query or body.
        int status = -1;
        std::string response = "stale";
        HRESULT hr = HttpPostJson( L"https://127.0.0.1:9/never?token=QUERYSECRET", {}, "BODYSECRET", status, response );
        check( FAILED( hr ) && status == 0 && response.empty(), "http_post_transport_failure_reported" );
        check( FAILED( HttpPostJson( L"http://login.live.com/", {}, "", status, response ) ), "http_post_requires_https" );
    }
    {
        ProofKey key;
        ProofKey::Create( key );
        std::string id = DeviceIdForKey( key );
        check( id == DeviceIdForKey( key ) && id.size() == 38 && id.front() == '{' && id.back() == '}' && id[15] == '4' && id[9] == '-',
               "device_id_stable_guid" );

        GameConfig config{ L"0000000040159362", L"35760C07" };
        AccountStore store( dir );
        XblSession session( config, key, store );
        bool allVerify = true;
        for ( size_t size : { (size_t)3, (size_t)20000 } ) // 20000 > 8192: the whole body is signed (ruling R5)
        {
            std::vector<uint8_t> body( size, 'x' );
            std::string header;
            HRESULT hr = session.Sign( "get", "https://profile.xboxlive.com/users/me/profile/settings?settings=Gamertag#frag",
                                       "XBL3.0 x=1;tok", body, header );
            auto blob = Base64Decode( header );
            uint64_t ft = 0;
            for ( int i = 4; i < 12 && blob.size() == 76; ++i ) ft = ft << 8 | blob[i];
            std::array<uint8_t, 64> rs{};
            if ( blob.size() == 76 ) std::copy( blob.begin() + 12, blob.end(), rs.begin() );
            auto payload = XblSignaturePayload( ft, "GET", "/users/me/profile/settings?settings=Gamertag", "XBL3.0 x=1;tok", body, SIZE_MAX );
            allVerify &= SUCCEEDED( hr ) && blob.size() == 76 && ft > 0 && Verifies( key.PublicBlob(), payload, rs );
        }
        check( allVerify, "session_sign_verifies_path_query_whole_body" );
        CachedToken none;
        check( session.GetToken( "http://xboxlive.com", none ) == E_GAMEUSER_NO_DEFAULT_USER && session.LastStatus( "http://xboxlive.com" ) == 0,
               "get_token_signed_out_is_no_default_user" );
    }
}

// Fake Xbox/MSA answers through SetHttpPostForTests: counts requests, never touches the network.
struct FakeXbox
{
    int requests = 0;
    int tokenStatus = 400, userStatus = 200, sisuStatus = 200, xstsStatus = 200;
    std::string tokenBody = R"({"error":"invalid_grant"})";

    HRESULT operator()( const std::wstring &url, const std::vector<std::pair<std::string, std::string>> &, const std::string &,
                        int &status, std::string &response )
    {
        ++requests;
        static const std::string ok = R"({"NotAfter":"2099-01-01T00:00:00Z","Token":"canned",)"
                                      R"("DisplayClaims":{"xui":[{"gtg":"Canned","xid":"2535400000000000","uhs":"42"}]}})";
        auto has = [&]( const wchar_t *part ) { return url.find( part ) != std::wstring::npos; };
        if ( has( L"oauth20_token" ) ) status = tokenStatus, response = tokenBody;
        else if ( has( L"device.auth" ) ) status = 200, response = ok;
        else if ( has( L"user.auth" ) ) status = userStatus, response = userStatus == 200 ? ok : "{}";
        else if ( has( L"sisu.xboxlive" ) ) status = sisuStatus, response = sisuStatus == 200 ? R"({"AuthorizationToken":)" + ok + "}" : "{}";
        else if ( has( L"xsts.auth" ) ) status = xstsStatus, response = xstsStatus == 200 ? ok : R"({"XErr":2148916233})";
        else status = 404, response = "{}";
        return S_OK;
    }
};

static void TestRetryLimits( const std::wstring &dir )
{
    GameConfig config{ L"0000000040159362", L"35760C07" };
    ProofKey key;
    ProofKey::Create( key );
    AccountStore store( dir );
    FakeXbox fake;
    SetHttpPostForTests( [&]( auto &url, auto &headers, auto &body, int &status, std::string &response ) {
        return fake( url, headers, body, status, response );
    } );

    {
        // The saved refresh token is refused (invalid_grant): asked once, then never again until a sign-in.
        store.Save( { "canned-refresh", dir + L"k.bin" } );
        XblSession session( config, key, store );
        session.SetRetryCooldown( 0 ); // so only the remembered rejection can be what stops the requests
        CachedToken token;
        bool first = session.GetToken( "http://xboxlive.com", token ) == E_GAMEUSER_NO_DEFAULT_USER && fake.requests == 1;
        bool quiet = true;
        for ( const char *rp : { "http://xboxlive.com", "achievements", "https://pocket.realms.minecraft.net/",
                                 "https://b980a380.minecraft.playfabapi.com/", "http://xboxlive.com" } )
            quiet &= session.GetToken( rp, token ) == E_GAMEUSER_NO_DEFAULT_USER;
        check( first && quiet && fake.requests == 1, "refused_refresh_token_not_asked_again" );
        store.Clear();
    }
    {
        // A 403 for one RP: no request for it during the cooldown, exactly one after it.
        fake.requests = 0, fake.xstsStatus = 403;
        XblSession session( config, key, store );
        HRESULT signIn = session.SignInWithMsaAccessToken( "canned-access" ); // device, user, SISU
        int afterSignIn = fake.requests;
        CachedToken token;
        bool refused = session.GetToken( "achievements", token ) == E_ACCESSDENIED && fake.requests == afterSignIn + 1;
        bool quiet = true;
        for ( int i = 0; i < 5; ++i ) quiet &= session.GetToken( "achievements", token ) == E_ACCESSDENIED;
        int duringCooldown = fake.requests;
        session.SetRetryCooldown( 0 ); // the cooldown has passed
        session.GetToken( "achievements", token );
        check( signIn == S_OK && afterSignIn == 3 && refused && quiet && duringCooldown == afterSignIn + 1 &&
                   fake.requests == afterSignIn + 2 && session.LastStatus( "achievements" ) == 403,
               "failed_rp_waits_out_cooldown" );
    }
    {
        // user.auth failing: the next token mints don't re-post it during the cooldown.
        fake.requests = 0, fake.xstsStatus = 200, fake.userStatus = 500;
        XblSession session( config, key, store );
        HRESULT signIn = session.SignInWithMsaAccessToken( "canned-access" ); // device, user (500), SISU
        int afterSignIn = fake.requests;
        CachedToken token;
        HRESULT realms = session.GetToken( "https://pocket.realms.minecraft.net/", token ); // SISU only
        check( signIn == S_OK && afterSignIn == 3 && realms == S_OK && fake.requests == afterSignIn + 1,
               "failed_user_token_waits_out_cooldown" );
    }
    SetHttpPostForTests( {} );
}

static constexpr char CannedDeviceCode[] = R"({"user_code":"TEST-CODE","device_code":"canned","verification_uri":)"
                                           R"("https://www.microsoft.com/link","expires_in":900,"interval":1})";

// Posts WM_CLOSE to the sign-in window delayMs after it appears (Wine's first window can take seconds), and
// records when.
static std::thread CloseSignInWindowAfter( DWORD delayMs, std::atomic<DWORD> &postedAt )
{
    return std::thread( [delayMs, &postedAt] {
        for ( int i = 0; i < 400; ++i, Sleep( 25 ) )
            if ( HWND window = FindWindowW( SignInWindowClass, nullptr ) )
            {
                Sleep( delayMs );
                postedAt = GetTickCount();
                PostMessageW( window, WM_CLOSE, 0, 0 );
                return;
            }
    } );
}

static void TestSignIn( const std::wstring &dir )
{
    GameConfig config{ L"0000000040159362", L"35760C07" };
    ProofKey key;
    ProofKey::Create( key );
    AccountStore store( dir );
    SavedAccount account;
    std::vector<std::string> opened;
    SetOpenBrowserForTests( [&]( const std::string &url ) { opened.push_back( url ); } );

    {
        // The code comes back at once, then Microsoft keeps saying "pending"; the window is closed after 500 ms.
        SetHttpPostForTests( [&]( const std::wstring &url, auto &, auto &, int &status, std::string &response ) {
            if ( url.find( L"oauth20_connect" ) != std::wstring::npos ) status = 200, response = CannedDeviceCode;
            else status = 400, response = R"({"error":"authorization_pending"})";
            return S_OK;
        } );
        XblSession session( config, key, store );
        std::atomic<DWORD> postedAt = 0;
        std::thread closer = CloseSignInWindowAfter( 500, postedAt );
        HRESULT hr = RunSignInDialog( session, nullptr );
        DWORD took = GetTickCount() - postedAt;
        closer.join();
        bool ok = hr == E_ABORT && postedAt && took < 2000 && opened.size() == 1 && opened[0] == "https://www.microsoft.com/link" &&
                  store.Load( account ) == E_GAMEUSER_NO_DEFAULT_USER;
        if ( !ok ) printf( "  dialog: hr %#lx %lu ms after WM_CLOSE, browser opened %zu time(s)\n", hr, took, opened.size() );
        check( ok, "dialog_cancel_aborts" );
    }
    {
        // The code is entered: Microsoft answers with tokens, Xbox signs in, the account is saved and the window closes.
        opened.clear();
        FakeXbox fake;
        fake.tokenStatus = 200;
        fake.tokenBody = R"({"access_token":"canned-access","refresh_token":"canned-refresh","expires_in":3600})";
        SetHttpPostForTests( [&]( const std::wstring &url, auto &headers, auto &body, int &status, std::string &response ) {
            if ( url.find( L"oauth20_connect" ) != std::wstring::npos ) return status = 200, response = CannedDeviceCode, S_OK;
            return fake( url, headers, body, status, response );
        } );
        XblSession session( config, key, store );
        HRESULT hr = RunSignInDialog( session, nullptr );
        ProofKey saved;
        bool keySaved = SUCCEEDED( store.Load( account ) ) && account.msaRefreshToken == "canned-refresh" &&
                        SUCCEEDED( ProofKey::Load( account.proofKeyPath, saved ) ) && saved.JwkJson() == key.JwkJson();
        check( hr == S_OK && keySaved && session.Identity().gamertag == "Canned" && !FindWindowW( SignInWindowClass, nullptr ),
               "dialog_sign_in_saves_account" );
        store.Clear();
        DeleteFileW( account.proofKeyPath.c_str() );
    }
    {
        // Signed in, the Realms token has 3 minutes left, and the network is down: the primed token is still served.
        store.Save( { "canned-refresh", dir + L"k.bin" } );
        int requests = 0;
        SetHttpPostForTests( [&]( auto &, auto &, auto &, int &status, std::string &response ) {
            ++requests, status = 0, response.clear();
            return HRESULT_FROM_WIN32( 12029 ); // ERROR_WINHTTP_CANNOT_CONNECT
        } );
        XblSession session( config, key, store );
        const std::string realms = "https://pocket.realms.minecraft.net/";
        session.PutTokenForTests( realms, Token( "primed", FiletimeNow() + 3 * Minute ) );
        CachedToken token;
        HRESULT hr = session.GetToken( realms, token );
        check( hr == S_OK && token.token == "primed" && requests == 1, "refresh_failure_keeps_cached_token" );
        store.Clear();
    }
    {
        // ForceRefresh mints a new token although the cached one is good.
        FakeXbox fake;
        SetHttpPostForTests( [&]( auto &url, auto &headers, auto &body, int &status, std::string &response ) {
            return fake( url, headers, body, status, response );
        } );
        XblSession session( config, key, store );
        HRESULT signIn = session.SignInWithMsaAccessToken( "canned-access" );
        const std::string realms = "https://pocket.realms.minecraft.net/";
        CachedToken token;
        session.GetToken( realms, token );
        int afterFirst = fake.requests;
        session.GetToken( realms, token );
        int cached = fake.requests;
        HRESULT forced = session.GetToken( realms, token, true );
        check( signIn == S_OK && cached == afterFirst && forced == S_OK && fake.requests == afterFirst + 1, "force_refresh_bypasses_cache" );
    }
    SetHttpPostForTests( {} );
    SetOpenBrowserForTests( {} );
}

static void TestBrowserHosts()
{
    check( IsMicrosoftSignInUrl( "https://www.microsoft.com/link" ) && IsMicrosoftSignInUrl( "https://microsoft.com/devicelogin" ) &&
               IsMicrosoftSignInUrl( "https://login.live.com/oauth20_remoteconnect.srf?otc=1" ) && IsMicrosoftSignInUrl( "https://live.com" ) &&
               IsMicrosoftSignInUrl( "https://WWW.Microsoft.COM:443/link" ),
           "browser_opens_microsoft_hosts" );
    check( !IsMicrosoftSignInUrl( "https://evil.example/link" ) && !IsMicrosoftSignInUrl( "https://microsoft.com.evil.example/" ) &&
               !IsMicrosoftSignInUrl( "https://evilmicrosoft.com/" ) && !IsMicrosoftSignInUrl( "https://www.microsoft.com@evil.example/" ) &&
               !IsMicrosoftSignInUrl( "http://www.microsoft.com/link" ) && !IsMicrosoftSignInUrl( "file:///C:/x" ),
           "browser_refuses_other_hosts" );
}

// Polls an async block for up to timeoutMs; E_PENDING if it is still running.
static HRESULT WaitAsync( XAsyncBlock &async, DWORD timeoutMs )
{
    HRESULT hr = XAsyncGetStatus( &async, FALSE );
    for ( DWORD start = GetTickCount(); hr == E_PENDING && GetTickCount() - start < timeoutMs; hr = XAsyncGetStatus( &async, FALSE ) )
        Sleep( 20 );
    return hr;
}

// XUser itself, offline: %LOCALAPPDATA% points at an empty folder, so no saved account is ever read.
static void TestXUserCancel( const std::wstring &dir )
{
    std::wstring appData = dir + L"appdata";
    CreateDirectoryW( appData.c_str(), nullptr );
    SetEnvironmentVariableW( L"LOCALAPPDATA", appData.c_str() );
    SetOpenBrowserForTests( []( const std::string & ) {} );
    SetHttpPostForTests( []( const std::wstring &url, auto &, auto &, int &status, std::string &response ) {
        if ( url.find( L"oauth20_connect" ) != std::wstring::npos ) status = 200, response = CannedDeviceCode;
        else status = 400, response = R"({"error":"authorization_pending"})";
        return S_OK;
    } );

    // A UI add, cancelled by the game while its window is up: E_ABORT soon, the window gone, and no lock left behind.
    XAsyncBlock ui{};
    HRESULT begin = x_user->XUserAddAsync( XUserAddOptions::None, &ui );
    bool windowShown = false;
    for ( int i = 0; i < 400 && !( windowShown = FindWindowW( SignInWindowClass, nullptr ) != nullptr ); ++i ) Sleep( 25 );
    DWORD cancelledAt = GetTickCount();
    XAsyncCancel( &ui );
    HRESULT status = WaitAsync( ui, 2000 );
    DWORD took = GetTickCount() - cancelledAt;
    XUserHandle user = nullptr;
    HRESULT result = x_user->XUserAddResult( &ui, &user );
    bool windowGone = false;
    for ( int i = 0; i < 40 && !( windowGone = !FindWindowW( SignInWindowClass, nullptr ) ); ++i ) Sleep( 25 );
    if ( status == E_PENDING ) printf( "  cancelled UI add still pending after %lu ms\n", took );
    check( begin == S_OK && windowShown && status == E_ABORT && took < 2000 && result == E_ABORT && !user && windowGone,
           "xuser_cancel_closes_sign_in_window" );

    XAsyncBlock silent{};
    begin = x_user->XUserAddAsync( XUserAddOptions::AddDefaultUserSilently, &silent );
    status = WaitAsync( silent, 5000 );
    if ( status == E_PENDING ) XAsyncCancel( &silent ), WaitAsync( silent, 60000 ); // don't leave it running on exit
    result = x_user->XUserAddResult( &silent, &user );
    check( begin == S_OK && status == E_GAMEUSER_NO_DEFAULT_USER && result == E_GAMEUSER_NO_DEFAULT_USER,
           "xuser_silent_add_after_cancel_completes" );

    SetHttpPostForTests( {} );
    SetOpenBrowserForTests( {} );
    RemoveDirectoryW( appData.c_str() ); // empty: nothing was signed in
}

int main()
{
    InitializeLogging();
    std::wstring dir = MakeTempDir();

    TestSignature();
    TestProofKey( dir );
    TestGameConfig();
    TestRelyingParties();
    TestTokenCache();
    TestAccountStore( dir );
    TestXblAuth( dir );
    TestRetryLimits( dir );
    TestSignIn( dir );
    TestBrowserHosts();
    TestXUserCancel( dir );

    RemoveTempDir( dir );
    printf( "%d failure(s)\n", failures );
    return failures;
}
