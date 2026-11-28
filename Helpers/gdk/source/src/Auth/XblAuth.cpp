/*
 * Xbox Game runtime Library
 *  Auth: Microsoft account device-code sign-in and the Xbox Live token chain
 *
 * Ported from BedrockOnLinux (MIT) bol/auth.py at e6c3965 and bol/config.py at 5a384fd; "auth.py:N" below is
 * the line in that auth.py. The Android client id 0000000048183522 is both the MSA client and the SISU AppId,
 * as there; the title's own MSAAppId (GameConfig) would need a Windows ticket instead.
 *
 * Nothing here logs a token, refresh token, device/user code, key, signature or request/response body: only
 * host + path, HTTP status and Xbox's numeric XErr.
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "XblAuth.h"
#include "RelyingParty.h"
#include "XblSignature.h"

#include <private/logging.h>
#include <xgameerr.h>

#include <bcrypt.h>
#include <winhttp.h>

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>

// bol/config.py:75-78
static constexpr char MsaClientId[] = "0000000048183522";
static constexpr char MsaScope[] = "service::user.auth.xboxlive.com::MBI_SSL";
static constexpr wchar_t MsaConnectUrl[] = L"https://login.live.com/oauth20_connect.srf";
static constexpr wchar_t MsaTokenUrl[] = L"https://login.live.com/oauth20_token.srf";

static constexpr char DeviceAuthUrl[] = "https://device.auth.xboxlive.com/device/authenticate"; // auth.py:1055
static constexpr char UserAuthUrl[] = "https://user.auth.xboxlive.com/user/authenticate";       // auth.py:1086
static constexpr char XstsAuthorizeUrl[] = "https://xsts.auth.xboxlive.com/xsts/authorize";     // auth.py:1130
static constexpr char SisuAuthorizeUrl[] = "https://sisu.xboxlive.com/authorize";               // auth.py:1162

static constexpr uint64_t Second = 10000000ULL; // FILETIME units
static constexpr uint64_t Margin = 5 * 60 * Second;
// SignInWithMsaAccessToken isn't told the access token's lifetime; refresh it after this long.
static constexpr uint64_t AssumedAccessLifetime = 60 * 60 * Second;

// ---- Minimal JSON reader (responses only) ----

namespace
{
struct Json
{
    enum Kind { Null, Bool, Number, String, Array, Object } kind = Null;
    std::string text; // string value or number literal
    bool boolean = false;
    std::vector<Json> items;
    std::vector<std::pair<std::string, Json>> fields;

    const Json *Get( std::string_view key ) const
    {
        if ( kind != Object ) return nullptr;
        for ( auto &[name, value] : fields )
            if ( name == key ) return &value;
        return nullptr;
    }
    const Json *At( size_t index ) const { return kind == Array && index < items.size() ? &items[index] : nullptr; }
};

class JsonReader
{
public:
    explicit JsonReader( std::string_view text ) : s_( text ) {}
    bool Read( Json &out )
    {
        if ( !Value( out, 0 ) ) return false;
        Space();
        return i_ == s_.size();
    }

private:
    void Space()
    {
        while ( i_ < s_.size() && ( s_[i_] == ' ' || s_[i_] == '\t' || s_[i_] == '\r' || s_[i_] == '\n' ) ) ++i_;
    }
    bool Literal( std::string_view word )
    {
        if ( s_.substr( i_, word.size() ) != word ) return false;
        i_ += word.size();
        return true;
    }
    static void PutUtf8( std::string &out, unsigned code )
    {
        if ( code < 0x80 ) out += (char)code;
        else if ( code < 0x800 ) out += { (char)( 0xc0 | code >> 6 ), (char)( 0x80 | ( code & 0x3f ) ) };
        else if ( code < 0x10000 )
            out += { (char)( 0xe0 | code >> 12 ), (char)( 0x80 | ( code >> 6 & 0x3f ) ), (char)( 0x80 | ( code & 0x3f ) ) };
        else
            out += { (char)( 0xf0 | code >> 18 ), (char)( 0x80 | ( code >> 12 & 0x3f ) ), (char)( 0x80 | ( code >> 6 & 0x3f ) ),
                     (char)( 0x80 | ( code & 0x3f ) ) };
    }
    bool Hex4( unsigned &code )
    {
        if ( i_ + 4 > s_.size() ) return false;
        code = 0;
        for ( int k = 0; k < 4; ++k )
        {
            char h = s_[i_++];
            int digit = h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : h >= 'A' && h <= 'F' ? h - 'A' + 10 : -1;
            if ( digit < 0 ) return false;
            code = code * 16 + digit;
        }
        return true;
    }
    bool String( std::string &out )
    {
        if ( i_ >= s_.size() || s_[i_] != '"' ) return false;
        ++i_;
        while ( i_ < s_.size() && s_[i_] != '"' )
        {
            char c = s_[i_++];
            if ( c != '\\' ) { out += c; continue; }
            if ( i_ >= s_.size() ) return false;
            switch ( char e = s_[i_++] )
            {
            case '"': case '\\': case '/': out += e; break;
            case 'b': out += '\b'; break;
            case 'f': out += '\f'; break;
            case 'n': out += '\n'; break;
            case 'r': out += '\r'; break;
            case 't': out += '\t'; break;
            case 'u':
            {
                unsigned code, low;
                if ( !Hex4( code ) ) return false;
                if ( code >= 0xd800 && code < 0xdc00 && Literal( "\\u" ) && Hex4( low ) && low >= 0xdc00 && low < 0xe000 )
                    code = 0x10000 + ( ( code - 0xd800 ) << 10 ) + ( low - 0xdc00 );
                PutUtf8( out, code );
                break;
            }
            default: return false;
            }
        }
        return i_++ < s_.size();
    }
    bool Value( Json &out, int depth )
    {
        if ( depth > 32 ) return false;
        Space();
        if ( i_ >= s_.size() ) return false;
        char c = s_[i_];
        if ( c == '"' ) return out.kind = Json::String, String( out.text );
        if ( c == 't' ) return out.kind = Json::Bool, out.boolean = true, Literal( "true" );
        if ( c == 'f' ) return out.kind = Json::Bool, Literal( "false" );
        if ( c == 'n' ) return Literal( "null" );
        if ( c == '[' )
        {
            out.kind = Json::Array;
            ++i_;
            Space();
            if ( i_ < s_.size() && s_[i_] == ']' ) return ++i_, true;
            for ( ;; )
            {
                if ( !Value( out.items.emplace_back(), depth + 1 ) ) return false;
                Space();
                if ( i_ < s_.size() && s_[i_] == ',' ) { ++i_; continue; }
                return i_ < s_.size() && s_[i_++] == ']';
            }
        }
        if ( c == '{' )
        {
            out.kind = Json::Object;
            ++i_;
            Space();
            if ( i_ < s_.size() && s_[i_] == '}' ) return ++i_, true;
            for ( ;; )
            {
                auto &[name, value] = out.fields.emplace_back();
                Space();
                if ( !String( name ) ) return false;
                Space();
                if ( i_ >= s_.size() || s_[i_++] != ':' || !Value( value, depth + 1 ) ) return false;
                Space();
                if ( i_ < s_.size() && s_[i_] == ',' ) { ++i_; continue; }
                return i_ < s_.size() && s_[i_++] == '}';
            }
        }
        size_t start = i_;
        while ( i_ < s_.size() && ( isdigit( (unsigned char)s_[i_] ) || ( s_[i_] && strchr( "+-.eE", s_[i_] ) ) ) ) ++i_;
        if ( i_ == start ) return false;
        out.kind = Json::Number;
        out.text = std::string( s_.substr( start, i_ - start ) );
        return true;
    }

    std::string_view s_;
    size_t i_ = 0;
};

std::string Str( const Json *value ) { return value && value->kind == Json::String ? value->text : std::string(); }

long long Int( const Json *value, long long fallback )
{
    if ( !value || ( value->kind != Json::Number && value->kind != Json::String ) || value->text.empty() ) return fallback;
    char *end = nullptr;
    long long n = strtoll( value->text.c_str(), &end, 10 );
    return end && *end == '\0' ? n : fallback;
}

bool ReadJson( std::string_view text, Json &out ) { return JsonReader( text ).Read( out ); }
} // namespace

// ---- Text helpers ----

static std::string JsonQuote( const std::string &text )
{
    std::string out = "\"";
    for ( unsigned char c : text )
    {
        if ( c == '"' || c == '\\' ) out += { '\\', (char)c };
        else if ( c < 0x20 )
        {
            char escaped[7];
            snprintf( escaped, sizeof( escaped ), "\\u%04x", c );
            out += escaped;
        }
        else out += (char)c;
    }
    return out + "\"";
}

// urllib.parse.urlencode (quote_plus), as bol/util.py http_post_form sends forms.
static std::string FormEncode( std::initializer_list<std::pair<const char *, std::string>> fields )
{
    static const char hex[] = "0123456789ABCDEF";
    std::string out;
    for ( auto &[name, value] : fields )
    {
        if ( !out.empty() ) out += '&';
        for ( std::string_view part : { std::string_view( name ), std::string_view( value ) } )
        {
            for ( unsigned char c : part )
            {
                if ( isalnum( c ) || c == '_' || c == '.' || c == '-' || c == '~' ) out += (char)c;
                else if ( c == ' ' ) out += '+';
                else out += { '%', hex[c >> 4], hex[c & 15] };
            }
            if ( part.data() == name ) out += '=';
        }
    }
    return out;
}

static std::string Narrow( const std::wstring &text )
{
    int size = WideCharToMultiByte( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0, nullptr, nullptr );
    std::string out( size, '\0' );
    WideCharToMultiByte( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size, nullptr, nullptr );
    return out;
}

static std::wstring Widen( std::string_view text )
{
    int size = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0 );
    std::wstring out( size, L'\0' );
    MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size );
    return out;
}

// Path + query of an absolute URL ("/" when it has none), without the fragment.
static std::string PathAndQuery( std::string_view url )
{
    size_t scheme = url.find( "://" );
    size_t at = url.find_first_of( "/?#", scheme == std::string_view::npos ? 0 : scheme + 3 );
    if ( at == std::string_view::npos ) return "/";
    std::string_view rest = url.substr( at );
    rest = rest.substr( 0, rest.find( '#' ) );
    if ( rest.empty() || rest[0] != '/' ) return "/" + std::string( rest );
    return std::string( rest );
}

std::string HttpLogLine( const std::wstring &url, int status )
{
    std::string text = Narrow( url );
    size_t scheme = text.find( "://" );
    std::string rest = text.substr( scheme == std::string::npos ? 0 : scheme + 3 );
    rest = rest.substr( 0, rest.find_first_of( "?#" ) );
    rest = rest.substr( rest.find( '@' ) == std::string::npos ? 0 : rest.find( '@' ) + 1 );
    return rest + " -> " + std::to_string( status );
}

bool ParseIsoTime( std::string_view text, uint64_t &filetime )
{
    SYSTEMTIME st{};
    int year, month, day, hour, minute, second, consumed = 0;
    std::string copy( text );
    if ( sscanf( copy.c_str(), "%4d-%2d-%2dT%2d:%2d:%2d%n", &year, &month, &day, &hour, &minute, &second, &consumed ) != 6 )
        return false;
    st.wYear = (WORD)year, st.wMonth = (WORD)month, st.wDay = (WORD)day;
    st.wHour = (WORD)hour, st.wMinute = (WORD)minute, st.wSecond = (WORD)second;
    FILETIME ft;
    if ( !SystemTimeToFileTime( &st, &ft ) ) return false;
    uint64_t value = ( (uint64_t)ft.dwHighDateTime << 32 ) | ft.dwLowDateTime;
    size_t i = consumed;
    if ( i < copy.size() && copy[i] == '.' )
    {
        uint64_t fraction = 0, scale = Second;
        for ( ++i; i < copy.size() && isdigit( (unsigned char)copy[i] ); ++i )
            if ( scale /= 10 ) fraction += ( copy[i] - '0' ) * scale;
        value += fraction;
    }
    if ( i < copy.size() && copy[i] != 'Z' ) return false; // XSTS answers in UTC
    filetime = value;
    return true;
}

std::string FormatIsoTime( uint64_t filetime )
{
    FILETIME ft{ (DWORD)filetime, (DWORD)( filetime >> 32 ) };
    SYSTEMTIME st;
    if ( !FileTimeToSystemTime( &ft, &st ) ) return "?";
    char text[32];
    snprintf( text, sizeof( text ), "%04u-%02u-%02uT%02u:%02u:%02uZ", st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond );
    return text;
}

// ---- HTTP ----

HRESULT HttpPostJson( const std::wstring &url, const std::vector<std::pair<std::string, std::string>> &headers,
                      const std::string &body, int &status, std::string &response )
{
    status = 0;
    response.clear();

    URL_COMPONENTS parts{};
    parts.dwStructSize = sizeof( parts );
    parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength = (DWORD)-1;
    if ( !WinHttpCrackUrl( url.c_str(), 0, 0, &parts ) || parts.nScheme != INTERNET_SCHEME_HTTPS ) return E_INVALIDARG;
    std::wstring host( parts.lpszHostName, parts.dwHostNameLength );
    std::wstring object( parts.lpszUrlPath, parts.dwUrlPathLength + parts.dwExtraInfoLength ); // path + query

    std::wstring headerText;
    bool haveType = false, haveAccept = false;
    for ( auto &[name, value] : headers )
    {
        haveType |= !_stricmp( name.c_str(), "Content-Type" );
        haveAccept |= !_stricmp( name.c_str(), "Accept" );
        headerText += Widen( name ) + L": " + Widen( value ) + L"\r\n";
    }
    if ( !haveType ) headerText += L"Content-Type: application/json\r\n";
    if ( !haveAccept ) headerText += L"Accept: application/json\r\n";

    auto close = []( HINTERNET handle ) { if ( handle ) WinHttpCloseHandle( handle ); };
    using Handle = std::unique_ptr<void, decltype( close )>;
    Handle session( WinHttpOpen( L"XboxRuntime", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0 ), close );
    Handle connection( session ? WinHttpConnect( session.get(), host.c_str(), parts.nPort, 0 ) : nullptr, close );
    Handle request( connection ? WinHttpOpenRequest( connection.get(), L"POST", object.c_str(), nullptr, WINHTTP_NO_REFERER,
                                                     WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE )
                               : nullptr,
                    close );
    // Never follow a redirect: a 307/308 would re-send the body, tokens and all, to wherever it points (ruling R7).
    // A 3xx comes back as a non-200 status, which every caller treats as a failure.
    DWORD redirects = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
    BOOL ok = request && WinHttpSetTimeouts( session.get(), 30000, 30000, 30000, 30000 ) &&
              WinHttpSetTimeouts( request.get(), 30000, 30000, 30000, 30000 ) &&
              WinHttpSetOption( request.get(), WINHTTP_OPTION_REDIRECT_POLICY, &redirects, sizeof( redirects ) ) &&
              WinHttpSendRequest( request.get(), headerText.c_str(), (DWORD)headerText.size(), (LPVOID)body.data(),
                                  (DWORD)body.size(), (DWORD)body.size(), 0 ) &&
              WinHttpReceiveResponse( request.get(), nullptr );
    DWORD code = 0, size = sizeof( code );
    ok = ok && WinHttpQueryHeaders( request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX,
                                    &code, &size, WINHTTP_NO_HEADER_INDEX );
    for ( DWORD available = 0; ok && WinHttpQueryDataAvailable( request.get(), &available ) && available; )
    {
        if ( response.size() + available > 4 * 1024 * 1024 ) { SetLastError( ERROR_INSUFFICIENT_BUFFER ); ok = FALSE; break; }
        size_t at = response.size();
        DWORD read = 0;
        response.resize( at + available );
        ok = WinHttpReadData( request.get(), response.data() + at, available, &read );
        response.resize( at + read );
    }
    if ( !ok )
    {
        HRESULT hr = HRESULT_FROM_WIN32( GetLastError() );
        WARN( "POST %s failed: %#lx\n", HttpLogLine( url, (int)code ).c_str(), hr );
        response.clear();
        return FAILED( hr ) ? hr : E_FAIL;
    }
    status = (int)code;
    INFO( "POST %s\n", HttpLogLine( url, status ).c_str() );
    return S_OK;
}

static HttpPostFunction httpForTests;

void SetHttpPostForTests( HttpPostFunction post ) { httpForTests = std::move( post ); }

// Every request goes through here.
static HRESULT Post( const std::wstring &url, const std::vector<std::pair<std::string, std::string>> &headers, const std::string &body,
                     int &status, std::string &response )
{
    if ( httpForTests ) return httpForTests( url, headers, body, status, response );
    return HttpPostJson( url, headers, body, status, response );
}

// bol/util.py:270-277 http_post_form: form body, JSON answer (also on 4xx).
static HRESULT MsaPost( const wchar_t *url, const std::string &form, int &status, std::string &response )
{
    return Post( url, { { "Accept", "application/json" }, { "Content-Type", "application/x-www-form-urlencoded" } }, form,
                         status, response );
}

// ---- Microsoft account ----

bool ParseDeviceCodeResponse( std::string_view text, DeviceCode &code )
{
    Json json;
    if ( !ReadJson( text, json ) ) return false;
    code.deviceCode = Str( json.Get( "device_code" ) );
    code.userCode = Str( json.Get( "user_code" ) );
    code.verificationUri = Str( json.Get( "verification_uri" ) );
    if ( code.verificationUri.empty() ) code.verificationUri = "https://www.microsoft.com/link"; // auth.py:173
    long long interval = Int( json.Get( "interval" ), 5 ), expiresIn = Int( json.Get( "expires_in" ), 900 ); // auth.py:178-179
    code.intervalSec = (int)std::max( interval ? interval : 5, 1LL );
    code.expiresFiletime = FiletimeNow() + (uint64_t)( expiresIn > 0 ? expiresIn : 900 ) * Second;
    return !code.deviceCode.empty() && !code.userCode.empty();
}

static HRESULT ParseMsaToken( std::string_view text, std::string &refreshToken, std::string &accessToken, bool *slowDown,
                              long long *expiresIn )
{
    Json json;
    if ( slowDown ) *slowDown = false;
    if ( !ReadJson( text, json ) ) return E_FAIL;
    std::string error = Str( json.Get( "error" ) );
    if ( error == "authorization_pending" ) return E_PENDING; // auth.py:191-193
    if ( error == "slow_down" )                               // auth.py:194-196
    {
        if ( slowDown ) *slowDown = true;
        return E_PENDING;
    }
    if ( error == "expired_token" || error == "authorization_declined" || error == "access_denied" ) return E_ABORT;
    if ( !error.empty() ) return E_ACCESSDENIED;
    std::string refresh = Str( json.Get( "refresh_token" ) ), access = Str( json.Get( "access_token" ) );
    if ( refresh.empty() || access.empty() ) return E_FAIL; // auth.py:126 / :200 want refresh_token
    refreshToken = refresh;
    accessToken = access;
    if ( expiresIn ) *expiresIn = Int( json.Get( "expires_in" ), 3600 );
    return S_OK;
}

HRESULT ParseMsaTokenResponse( std::string_view json, std::string &refreshToken, std::string &accessToken, bool *slowDown )
{
    return ParseMsaToken( json, refreshToken, accessToken, slowDown, nullptr );
}

HRESULT MsaDeviceCodeStart( DeviceCode &code )
{
    int status = 0;
    std::string response;
    // auth.py:167-169 NativeAuth._flow
    HRESULT hr = MsaPost( MsaConnectUrl,
                          FormEncode( { { "client_id", MsaClientId }, { "scope", MsaScope }, { "response_type", "device_code" } } ),
                          status, response );
    if ( FAILED( hr ) ) return hr;
    if ( !ParseDeviceCodeResponse( response, code ) )
    {
        WARN( "device-code request answered HTTP %d without a device code\n", status );
        return E_FAIL;
    }
    return S_OK;
}

HRESULT MsaDeviceCodePoll( const DeviceCode &code, std::string &refreshToken, std::string &accessToken, HANDLE cancel )
{
    if ( FiletimeNow() >= code.expiresFiletime ) return E_ABORT;
    int status = 0;
    std::string response;
    // auth.py:186-188: legacy live.com grant string, no scope
    HRESULT hr = MsaPost( MsaTokenUrl,
                          FormEncode( { { "client_id", MsaClientId }, { "grant_type", "device_code" }, { "device_code", code.deviceCode } } ),
                          status, response );
    if ( FAILED( hr ) ) return hr;
    bool slowDown = false;
    hr = ParseMsaToken( response, refreshToken, accessToken, &slowDown, nullptr );
    if ( slowDown ) // auth.py:195 adds 5 s to the interval
    {
        if ( !cancel ) Sleep( 5000 );
        else if ( WaitForSingleObject( cancel, 5000 ) == WAIT_OBJECT_0 ) return E_ABORT;
    }
    return hr;
}

static HRESULT MsaRefreshFor( std::string &refreshToken, std::string &accessToken, long long &expiresIn )
{
    int status = 0;
    std::string response, refresh, access;
    // auth.py:123-125 msa_refresh_result
    HRESULT hr = MsaPost( MsaTokenUrl,
                          FormEncode( { { "client_id", MsaClientId }, { "scope", MsaScope }, { "grant_type", "refresh_token" },
                                        { "refresh_token", refreshToken } } ),
                          status, response );
    if ( FAILED( hr ) ) return hr;
    hr = ParseMsaToken( response, refresh, access, nullptr, &expiresIn );
    if ( FAILED( hr ) )
    {
        WARN( "Microsoft refused the saved sign-in (HTTP %d)\n", status );
        return hr == E_PENDING ? E_FAIL : hr;
    }
    refreshToken = refresh;
    accessToken = access;
    return S_OK;
}

HRESULT MsaRefresh( std::string &refreshToken, std::string &accessToken )
{
    long long expiresIn = 0;
    return MsaRefreshFor( refreshToken, accessToken, expiresIn );
}

// ---- Xbox Live ----

std::string DeviceIdForKey( const ProofKey &key )
{
    std::vector<uint8_t> blob = key.PublicBlob();
    uint8_t hash[32]{};
    BCRYPT_ALG_HANDLE sha = nullptr;
    if ( !BCryptOpenAlgorithmProvider( &sha, BCRYPT_SHA256_ALGORITHM, nullptr, 0 ) )
    {
        BCryptHash( sha, nullptr, 0, blob.data(), (ULONG)blob.size(), hash, sizeof( hash ) );
        BCryptCloseAlgorithmProvider( sha, 0 );
    }
    hash[6] = ( hash[6] & 0x0f ) | 0x40; // shaped like auth.py's "{" + uuid4 + "}" (auth.py:1000)
    hash[8] = ( hash[8] & 0x3f ) | 0x80;
    char text[40];
    snprintf( text, sizeof( text ), "{%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x}", hash[0], hash[1],
              hash[2], hash[3], hash[4], hash[5], hash[6], hash[7], hash[8], hash[9], hash[10], hash[11], hash[12], hash[13],
              hash[14], hash[15] );
    return text;
}

// auth.py:1055-1065
std::string DeviceTokenBody( const std::string &deviceId, const std::string &proofKeyJwk )
{
    return "{\"RelyingParty\":\"http://auth.xboxlive.com\",\"TokenType\":\"JWT\",\"Properties\":{\"AuthMethod\":\"ProofOfPossession\","
           "\"Id\":" + JsonQuote( deviceId ) + ",\"DeviceType\":\"Win32\",\"Version\":\"10.0.22631\",\"ProofKey\":" + proofKeyJwk + "}}";
}

// auth.py:1086-1093
std::string UserTokenBody( const std::string &msaAccessToken )
{
    return "{\"RelyingParty\":\"http://auth.xboxlive.com\",\"TokenType\":\"JWT\",\"Properties\":{\"AuthMethod\":\"RPS\","
           "\"SiteName\":\"user.auth.xboxlive.com\",\"RpsTicket\":" + JsonQuote( "t=" + msaAccessToken ) + "}}";
}

// auth.py:1120-1134 _xsts_user
std::string XstsBody( const std::string &rp, const std::string &userToken, const std::string *deviceToken,
                      const std::string *proofKeyJwk )
{
    std::string properties = "{\"SandboxId\":\"RETAIL\",\"UserTokens\":[" + JsonQuote( userToken ) + "]";
    if ( deviceToken && proofKeyJwk ) properties += ",\"DeviceToken\":" + JsonQuote( *deviceToken ) + ",\"ProofKey\":" + *proofKeyJwk;
    return "{\"RelyingParty\":" + JsonQuote( rp ) + ",\"TokenType\":\"JWT\",\"Properties\":" + properties + "}}";
}

// auth.py:1162-1174 _sisu
std::string SisuBody( const std::string &msaAccessToken, const std::string &deviceToken, const std::string &rp,
                      const std::string &proofKeyJwk )
{
    return "{\"AccessToken\":" + JsonQuote( "t=" + msaAccessToken ) + ",\"AppId\":\"0000000048183522\",\"deviceToken\":" +
           JsonQuote( deviceToken ) + ",\"Sandbox\":\"RETAIL\",\"UseModernGamertag\":true,\"SiteName\":\"user.auth.xboxlive.com\","
           "\"RelyingParty\":" + JsonQuote( rp ) + ",\"OfferTermsAcceptance\":true,\"AcceptOffers\":true,\"ProofKey\":" +
           proofKeyJwk + "}";
}

bool ParseXstsResponse( std::string_view text, CachedToken &token, bool sisu )
{
    Json json;
    if ( !ReadJson( text, json ) ) return false;
    const Json *root = sisu ? json.Get( "AuthorizationToken" ) : &json; // auth.py:1230
    if ( !root ) return false;
    CachedToken out{};
    out.token = Str( root->Get( "Token" ) );
    if ( out.token.empty() || !ParseIsoTime( Str( root->Get( "NotAfter" ) ), out.expiresFiletime ) ) return false;
    const Json *claims = root->Get( "DisplayClaims" );
    const Json *xui = claims ? claims->Get( "xui" ) : nullptr;
    if ( const Json *user = xui ? xui->At( 0 ) : nullptr ) // auth.py:1249, 1327-1328
    {
        out.userHash = Str( user->Get( "uhs" ) );
        out.xuid = Str( user->Get( "xid" ) );
        out.gamertag = Str( user->Get( "gtg" ) );
    }
    token = out;
    return true;
}

static HRESULT SignRequest( const ProofKey &key, std::string_view method, std::string_view url, std::string_view authorization,
                            std::span<const uint8_t> body, std::string &signatureHeader )
{
    uint64_t filetime = FiletimeNow();
    // Whole body (controller ruling R5; neither auth.py nor native5 truncates).
    std::vector<uint8_t> payload = XblSignaturePayload( filetime, method, PathAndQuery( url ), authorization, body, SIZE_MAX );
    std::array<uint8_t, 64> rs;
    HRESULT hr = key.Sign( payload, rs );
    if ( FAILED( hr ) ) return hr;
    signatureHeader = XblSignatureHeader( filetime, rs );
    return S_OK;
}

// auth.py:1035-1053 _xbl_post: signed JSON POST with XAL's headers.
static HRESULT XblPost( const ProofKey &key, const char *url, const std::string &body, int &status, std::string &response )
{
    std::string signature;
    HRESULT hr = SignRequest( key, "POST", url, "", std::span( (const uint8_t *)body.data(), body.size() ), signature );
    if ( FAILED( hr ) ) return hr;
    hr = Post( Widen( url ),
                       { { "User-Agent", "XAL Xbox Live Game (Windows; SDK; 1.0.0.0)" }, // auth.py:1043-1046
                         { "Content-Type", "application/json" },
                         { "x-xbl-contract-version", "1" },
                         { "Signature", signature } },
                       body, status, response );
    if ( SUCCEEDED( hr ) && status != 200 )
    {
        Json json;
        long long xerr = ReadJson( response, json ) ? Int( json.Get( "XErr" ), 0 ) : 0;
        if ( xerr ) WARN( "%s answered HTTP %d, XErr %lld\n", PathAndQuery( url ).c_str(), status, xerr );
    }
    return hr;
}

static HRESULT HttpFailure( HRESULT hr, int status )
{
    if ( FAILED( hr ) ) return hr;
    return status == 401 || status == 403 ? E_ACCESSDENIED : E_FAIL;
}

HRESULT XblDeviceToken( const ProofKey &key, CachedToken &token, int &status )
{
    std::string response;
    HRESULT hr = XblPost( key, DeviceAuthUrl, DeviceTokenBody( DeviceIdForKey( key ), key.JwkJson() ), status, response );
    if ( SUCCEEDED( hr ) && status == 200 && ParseXstsResponse( response, token ) ) return S_OK;
    return HttpFailure( hr, status );
}

XblSession::XblSession( const GameConfig &config, ProofKey &key, AccountStore &store ) : config_( config ), key_( key ), store_( store ) {}

void XblSession::SetStatus( const std::string &rp, int status )
{
    std::lock_guard guard( statusLock_ );
    status_[rp] = status;
}

int XblSession::LastStatus( const std::string &rp )
{
    std::lock_guard guard( statusLock_ );
    auto found = status_.find( rp );
    return found == status_.end() ? 0 : found->second;
}

// Brings the MSA access token, device token and user token up to date (auth.py:1055-1118).
HRESULT XblSession::RefreshChain( Chain &out )
{
    std::lock_guard guard( chainLock_ );
    uint64_t now = FiletimeNow();
    HRESULT hr;

    if ( chain_.msaAccessExpires <= now + Margin )
    {
        SavedAccount account;
        std::string access;
        long long expiresIn = 0;
        // Once Microsoft has refused the saved refresh token, don't ask again until the next sign-in.
        if ( !msaRejected_ && SUCCEEDED( store_.Load( account ) ) )
        {
            hr = MsaRefreshFor( account.msaRefreshToken, access, expiresIn );
            if ( SUCCEEDED( hr ) )
            {
                if ( FAILED( store_.Save( account ) ) ) WARN( "could not save the refreshed sign-in\n" ); // rotated token
                chain_.msaAccess = access;
                chain_.msaAccessExpires = now + (uint64_t)std::max( expiresIn, 60LL ) * Second;
            }
            else if ( hr == E_ACCESSDENIED || hr == E_ABORT ) msaRejected_ = true; // an OAuth error answer, e.g. invalid_grant
        }
        if ( chain_.msaAccess.empty() || chain_.msaAccessExpires <= now ) return E_GAMEUSER_NO_DEFAULT_USER;
    }

    if ( chain_.deviceExpires <= now + Margin )
    {
        CachedToken device;
        int status = 0;
        hr = XblDeviceToken( key_, device, status );
        SetStatus( "device", status );
        if ( FAILED( hr ) ) return hr;
        chain_.deviceToken = device.token;
        chain_.deviceExpires = device.expiresFiletime;
    }

    if ( chain_.userExpires <= now + Margin && ( !userFailedAt_ || now >= userFailedAt_ + retryCooldown_ ) )
    {
        // Optional, as in auth.py:1084-1118: it only feeds the XSTS fallback and the achievements token.
        CachedToken user;
        int status = 0;
        std::string response;
        hr = XblPost( key_, UserAuthUrl, UserTokenBody( chain_.msaAccess ), status, response );
        SetStatus( "user", status );
        if ( SUCCEEDED( hr ) && status == 200 && ParseXstsResponse( response, user ) )
            chain_.userToken = user.token, chain_.userExpires = user.expiresFiletime, userFailedAt_ = 0;
        else
            chain_.userToken.clear(), chain_.userExpires = 0, userFailedAt_ = now;
    }

    out = chain_;
    return S_OK;
}

// One relying-party token: SISU first, then XSTS bound to the device, then plain XSTS (auth.py:1218-1238 _authorize).
// The achievements key is a user-only XSTS token for http://xboxlive.com (auth.py:1198-1199, patch 0003).
HRESULT XblSession::Mint( const std::string &rp, CachedToken &token )
{
    Chain chain;
    HRESULT hr = RefreshChain( chain );
    if ( FAILED( hr ) ) return hr;
    std::string jwk = key_.JwkJson(), response;
    int status = 0;

    if ( rp == AchievementsTokenKey )
    {
        if ( chain.userToken.empty() ) return E_ACCESSDENIED;
        hr = XblPost( key_, XstsAuthorizeUrl, XstsBody( std::string( XboxLiveRelyingParty ), chain.userToken, nullptr, nullptr ),
                      status, response );
        SetStatus( rp, status );
        return SUCCEEDED( hr ) && status == 200 && ParseXstsResponse( response, token ) ? S_OK : HttpFailure( hr, status );
    }

    hr = XblPost( key_, SisuAuthorizeUrl, SisuBody( chain.msaAccess, chain.deviceToken, rp, jwk ), status, response );
    SetStatus( rp, status );
    if ( SUCCEEDED( hr ) && status == 200 && ParseXstsResponse( response, token, true ) ) return S_OK;
    // auth.py gates the fallback on the achievements XSTS call working; a usable user token is the same test.
    if ( chain.userToken.empty() ) return HttpFailure( hr, status );
    for ( bool deviceBound : { true, false } )
    {
        hr = XblPost( key_, XstsAuthorizeUrl,
                      XstsBody( rp, chain.userToken, deviceBound ? &chain.deviceToken : nullptr, deviceBound ? &jwk : nullptr ), status,
                      response );
        SetStatus( rp, status );
        if ( SUCCEEDED( hr ) && status == 200 && ParseXstsResponse( response, token ) )
        {
            INFO( "SISU refused %s; minted it through XSTS%s\n", rp.c_str(), deviceBound ? " (device-bound)" : "" );
            return S_OK;
        }
    }
    return HttpFailure( hr, status );
}

HRESULT XblSession::SignInWithMsaAccessToken( const std::string &accessToken )
{
    {
        std::lock_guard guard( chainLock_ );
        chain_.msaAccess = accessToken;
        chain_.msaAccessExpires = FiletimeNow() + AssumedAccessLifetime;
        chain_.userToken.clear(), chain_.userExpires = 0, userFailedAt_ = 0; // new account: new user token
        msaRejected_ = false;
    }
    {
        std::lock_guard guard( statusLock_ );
        failures_.clear();
    }
    CachedToken identity;
    HRESULT hr = Mint( std::string( XboxLiveRelyingParty ), identity );
    if ( FAILED( hr ) ) return hr;
    if ( identity.xuid.empty() || identity.userHash.empty() ) return E_FAIL;
    cache_.Put( std::string( XboxLiveRelyingParty ), identity );
    {
        std::lock_guard guard( identityLock_ );
        identity_ = identity;
    }
    INFO( "signed in as %s\n", identity.gamertag.c_str() );
    return S_OK;
}

CachedToken XblSession::Identity() const
{
    std::lock_guard guard( identityLock_ );
    return identity_;
}

HRESULT XblSession::SaveAccount( const std::string &msaRefreshToken )
{
    std::wstring dir = store_.Dir();
    if ( dir.empty() ) return E_UNEXPECTED;
    if ( !CreateDirectoryW( dir.c_str(), nullptr ) && GetLastError() != ERROR_ALREADY_EXISTS ) return HRESULT_FROM_WIN32( GetLastError() );
    SavedAccount account{ msaRefreshToken, dir + L"proofkey.bin" };
    HRESULT hr = key_.Save( account.proofKeyPath ); // the key first, so a saved account never points at nothing
    return FAILED( hr ) ? hr : store_.Save( account );
}

HRESULT XblSession::GetToken( const std::string &rp, CachedToken &token, bool forceRefresh )
{
    return cache_.Get(
        rp,
        [&]( CachedToken &fresh ) {
            uint64_t now = FiletimeNow();
            {
                // A failed RP isn't asked again for retryCooldown_; TokenCache serves a still-valid token meanwhile.
                std::lock_guard guard( statusLock_ );
                auto failed = failures_.find( rp );
                if ( failed != failures_.end() && now < failed->second.first + retryCooldown_ ) return failed->second.second;
            }
            HRESULT hr = Mint( rp, fresh );
            std::lock_guard guard( statusLock_ );
            if ( FAILED( hr ) ) failures_[rp] = { now, hr };
            else failures_.erase( rp );
            return hr;
        },
        token, forceRefresh );
}

HRESULT XblSession::Sign( const char *method, const char *url, const std::string &authorization, std::span<const uint8_t> body,
                          std::string &signatureHeader )
{
    if ( !method || !url ) return E_INVALIDARG;
    return SignRequest( key_, method, url, authorization, body, signatureHeader );
}
