/*
 * Xbox Game runtime Library
 *  signintest: the live Xbox Live sign-in chain (Milestone 0).
 *
 *  signintest.exe                 saved account -> "silent: ok"; else device-code sign-in, saved to
 *                                 %LOCALAPPDATA%\XboxRuntime\. Then one token per relying party.
 *  signintest.exe --no-browser    the same, without opening the browser
 *  signintest.exe --device-token  only the device token, with a throwaway key (no account, nothing saved)
 *
 *  Prints the gamertag, xuid length, HTTP statuses and expiry times; never a token or key. The device code
 *  appears only in the "Go to ... and enter ..." line.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include <windows.h>
#include <shellapi.h>
#include <private/logging.h>

#include "../src/Auth/AccountStore.h"
#include "../src/Auth/GameConfig.h"
#include "../src/Auth/ProofKey.h"
#include "../src/Auth/XblAuth.h"

#include <cstdio>
#include <cstring>
#include <string>

// MicrosoftGame.config in the working folder (the game's), else beside the exe.
static GameConfig LoadConfig()
{
    std::vector<uint8_t> xml;
    GameConfig config;
    if ( SUCCEEDED( ReadFileBytes( L"MicrosoftGame.config", xml ) ) &&
         ParseGameConfig( std::string_view( (const char *)xml.data(), xml.size() ), config ) )
        return config;
    return LoadGameConfigBesideExe();
}

static HRESULT LoadOrCreateKey( const std::wstring &path, ProofKey &key )
{
    if ( SUCCEEDED( ProofKey::Load( path, key ) ) ) return S_OK;
    HRESULT hr = ProofKey::Create( key );
    return FAILED( hr ) ? hr : key.Save( path );
}

static int DeviceTokenOnly()
{
    ProofKey key;
    CachedToken device{};
    int status = 0;
    HRESULT hr = ProofKey::Create( key );
    if ( SUCCEEDED( hr ) ) hr = XblDeviceToken( key, device, status );
    printf( "device token: status=%d expires=%s hr=%#lx\n", status, SUCCEEDED( hr ) ? FormatIsoTime( device.expiresFiletime ).c_str() : "-", hr );
    return SUCCEEDED( hr ) ? 0 : 1;
}

int main( int argc, char **argv )
{
    InitializeLogging();
    bool openBrowser = true;
    for ( int i = 1; i < argc; ++i )
    {
        if ( !strcmp( argv[i], "--device-token" ) ) return DeviceTokenOnly();
        if ( !strcmp( argv[i], "--no-browser" ) ) openBrowser = false;
    }
    setvbuf( stdout, nullptr, _IONBF, 0 );

    GameConfig config = LoadConfig();
    printf( "title %ls (SISU AppId is the Android one, 0000000048183522)\n", config.titleId.c_str() );

    AccountStore store;
    SavedAccount account;
    ProofKey key;
    std::string access;
    HRESULT hr;
    bool silent = SUCCEEDED( store.Load( account ) );

    if ( silent )
    {
        if ( account.proofKeyPath.empty() ) account.proofKeyPath = AccountStore::DefaultDir() + L"proofkey.bin";
        hr = LoadOrCreateKey( account.proofKeyPath, key );
        if ( SUCCEEDED( hr ) ) hr = MsaRefresh( account.msaRefreshToken, access );
        if ( SUCCEEDED( hr ) ) hr = store.Save( account ); // Microsoft rotates the refresh token
    }
    else
    {
        DeviceCode code{};
        hr = MsaDeviceCodeStart( code );
        if ( FAILED( hr ) )
        {
            printf( "device-code request failed (%#lx)\n", hr );
            return 1;
        }
        printf( "Go to %s and enter %s\n", code.verificationUri.c_str(), code.userCode.c_str() );
        if ( openBrowser ) ShellExecuteA( nullptr, "open", code.verificationUri.c_str(), nullptr, nullptr, SW_SHOWNORMAL );

        // Nothing is written until Microsoft answers with a token: stopping here leaves the prefix signed out.
        do
        {
            Sleep( code.intervalSec * 1000 );
            hr = MsaDeviceCodePoll( code, account.msaRefreshToken, access );
        } while ( hr == E_PENDING );
        if ( FAILED( hr ) )
        {
            printf( "sign-in %s (%#lx)\n", hr == E_ABORT ? "expired or declined" : "failed", hr );
            return 1;
        }
        account.proofKeyPath = AccountStore::DefaultDir() + L"proofkey.bin";
        CreateDirectoryW( AccountStore::DefaultDir().c_str(), nullptr );
        hr = LoadOrCreateKey( account.proofKeyPath, key ); // the key first, so a saved account never points at nothing
        if ( SUCCEEDED( hr ) ) hr = store.Save( account );
        printf( "account saved: %s\n", SUCCEEDED( hr ) ? "yes" : "no" );
    }

    XblSession session( config, key, store );
    if ( SUCCEEDED( hr ) ) hr = session.SignInWithMsaAccessToken( access );
    if ( silent ) printf( "silent: %s\n", SUCCEEDED( hr ) ? "ok" : "failed" );
    printf( "device status=%d user status=%d\n", session.LastStatus( "device" ), session.LastStatus( "user" ) );
    if ( FAILED( hr ) )
    {
        printf( "sign-in failed (%#lx), rp=http://xboxlive.com status=%d\n", hr, session.LastStatus( "http://xboxlive.com" ) );
        return 1;
    }
    printf( "gamertag %s\nxuid length %zu\n", session.Identity().gamertag.c_str(), session.Identity().xuid.size() );

    int failures = 0;
    for ( const char *rp : { "http://xboxlive.com",
                             "https://pocket.realms.minecraft.net/",        // Realms (auth.py:1278)
                             "https://b980a380.minecraft.playfabapi.com/", // PlayFab (auth.py:1255)
                             "achievements" } )                            // user-only XSTS (AchievementsTokenKey)
    {
        CachedToken token{};
        hr = session.GetToken( rp, token );
        printf( "rp=%s status=%d expires=%s%s\n", rp, session.LastStatus( rp ),
                SUCCEEDED( hr ) ? FormatIsoTime( token.expiresFiletime ).c_str() : "-", SUCCEEDED( hr ) ? "" : " FAILED" );
        failures += FAILED( hr );
    }
    return failures;
}
