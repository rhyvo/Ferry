/*
 * Xbox Game runtime Library
 *  Auth: Microsoft account device-code sign-in and the Xbox Live token chain
 *  (device token, user token, SISU authorize, XSTS per relying party)
 *
 * Flow, endpoints, headers and JSON names ported from BedrockOnLinux (MIT) bol/auth.py
 * (NativeAuth._flow, msa_refresh_result, xbl_preauth) and bol/config.py (MSA_* constants),
 * with the Android client id / SISU AppId 0000000048183522 it uses.
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#pragma once

#include <windows.h>

#include "AccountStore.h"
#include "GameConfig.h"
#include "ProofKey.h"
#include "TokenCache.h"

#include <atomic>
#include <cstdint>
#include <functional>
#include <map>
#include <mutex>
#include <span>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

// TokenCache key for achievements.xboxlive.com: a user-only XSTS token for http://xboxlive.com (patch 0003).
inline constexpr std::string_view AchievementsTokenKey = "achievements";

struct DeviceCode
{
    std::string userCode;
    std::string verificationUri;
    std::string deviceCode;
    int intervalSec;
    uint64_t expiresFiletime;
};

// Starts a Microsoft account device-code sign-in.
HRESULT MsaDeviceCodeStart( DeviceCode &code );
// One poll: E_PENDING while the user hasn't finished, E_ABORT when the code expired or was declined.
// cancel (optional): the sign-in dialog's cancel event; the slow_down wait ends early with E_ABORT when it is set.
HRESULT MsaDeviceCodePoll( const DeviceCode &code, std::string &refreshToken, std::string &accessToken, HANDLE cancel = nullptr );
// Trades refreshToken for a new access token; refreshToken is replaced when Microsoft rotates it.
HRESULT MsaRefresh( std::string &refreshToken, std::string &accessToken );

// HTTPS POST over WinHTTP (30 s timeouts, redirects never followed: a 3xx is returned as its status). Content-Type defaults to application/json. S_OK whenever an HTTP
// status came back (any status); a transport failure returns its error. Logs host + path and status only.
HRESULT HttpPostJson( const std::wstring &url, const std::vector<std::pair<std::string, std::string>> &headers,
                      const std::string &body, int &status, std::string &response );

// The device token alone (auth.py:1055): needs no account, so it checks signing and reachability offline of a sign-in.
HRESULT XblDeviceToken( const ProofKey &key, CachedToken &token, int &status );

using HttpPostFunction = std::function<HRESULT( const std::wstring &url, const std::vector<std::pair<std::string, std::string>> &headers,
                                                  const std::string &body, int &status, std::string &response )>;
// Tests only: send every sign-in request to post instead of WinHTTP; an empty function restores WinHTTP.
void SetHttpPostForTests( HttpPostFunction post );

class XblSession
{
public:
    XblSession( const GameConfig &config, ProofKey &key, AccountStore &store );

    // Device token, user token, then SISU authorize for http://xboxlive.com (XSTS as the fallback), which
    // fills Identity().
    HRESULT SignInWithMsaAccessToken( const std::string &accessToken );
    // XSTS for rp (or AchievementsTokenKey), minted through the TokenCache; forceRefresh mints a new one even when
    // the cached token is good. Blocks on HTTPS: never call it on a game thread.
    HRESULT GetToken( const std::string &rp, CachedToken &token, bool forceRefresh = false );
    // The "Signature" header for a request, signed with the proof key (whole body, path + query).
    HRESULT Sign( const char *method, const char *url, const std::string &authorization, std::span<const uint8_t> body,
                  std::string &signatureHeader );
    // A copy: game threads read it while a sign-in may be writing it.
    CachedToken Identity() const;
    // True once Microsoft refused the saved refresh token (until the next SignInWithMsaAccessToken).
    bool SignInRefused() const { return msaRejected_; }
    // Saves the proof key (proofkey.bin) and then msaRefreshToken (account.json) in the store's folder, so the
    // next start signs in silently.
    HRESULT SaveAccount( const std::string &msaRefreshToken );
    // HTTP status of the last token request made for rp (0 if none was made).
    int LastStatus( const std::string &rp );
    // After a failed token (or user token) request, the same request isn't retried for this long (FILETIME
    // units; 60 s by default). Settable for tests.
    void SetRetryCooldown( uint64_t ticks ) { retryCooldown_ = ticks; }
    // Tests only: put a token in the cache as if it had been minted.
    void PutTokenForTests( const std::string &rp, const CachedToken &token ) { cache_.Put( rp, token ); }

private:
    struct Chain
    {
        std::string msaAccess, deviceToken, userToken;
        uint64_t msaAccessExpires = 0, deviceExpires = 0, userExpires = 0;
    };
    HRESULT RefreshChain( Chain &chain );
    HRESULT Mint( const std::string &rp, CachedToken &token );
    void SetStatus( const std::string &rp, int status );

    GameConfig config_; // the title; SISU uses the Android AppId (see XblAuth.cpp), so it is informational here
    ProofKey &key_;
    AccountStore &store_;
    TokenCache cache_;
    mutable std::mutex identityLock_;
    CachedToken identity_{};

    std::mutex chainLock_; // taken inside TokenCache fetches, never the other way round
    Chain chain_;
    std::atomic<bool> msaRejected_ = false; // Microsoft refused the saved refresh token; cleared by SignInWithMsaAccessToken
    uint64_t userFailedAt_ = 0;
    std::atomic<uint64_t> retryCooldown_ = 60ULL * 10000000ULL;
    std::mutex statusLock_; // taken last
    std::map<std::string, int> status_;
    std::map<std::string, std::pair<uint64_t, HRESULT>> failures_; // rp -> when it last failed, and how
};

// ---- Exposed for the offline tests ----

// A device id stable for the key: "{8-4-4-4-12}" from the SHA-256 of its public blob.
std::string DeviceIdForKey( const ProofKey &key );
std::string DeviceTokenBody( const std::string &deviceId, const std::string &proofKeyJwk );
std::string UserTokenBody( const std::string &msaAccessToken );
std::string XstsBody( const std::string &rp, const std::string &userToken, const std::string *deviceToken,
                      const std::string *proofKeyJwk );
std::string SisuBody( const std::string &msaAccessToken, const std::string &deviceToken, const std::string &rp,
                      const std::string &proofKeyJwk );

bool ParseDeviceCodeResponse( std::string_view json, DeviceCode &code );
// S_OK with tokens, E_PENDING (authorization_pending / slow_down), E_ABORT (expired / declined), E_ACCESSDENIED
// for any other OAuth error, E_FAIL when unreadable. slowDown is set for "slow_down".
HRESULT ParseMsaTokenResponse( std::string_view json, std::string &refreshToken, std::string &accessToken, bool *slowDown );
// Token, NotAfter and DisplayClaims.xui[0] (uhs, xid, gtg) of a device/user/XSTS response, or of SISU's
// AuthorizationToken when sisu is true.
bool ParseXstsResponse( std::string_view json, CachedToken &token, bool sisu = false );
// ISO 8601 UTC ("2026-11-28T03:04:05.1234567Z") <-> FILETIME.
bool ParseIsoTime( std::string_view text, uint64_t &filetime );
std::string FormatIsoTime( uint64_t filetime );
// "host/path -> status" (no query, no body): what HttpPostJson logs.
std::string HttpLogLine( const std::wstring &url, int status );
