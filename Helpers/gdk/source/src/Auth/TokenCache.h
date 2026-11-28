/*
 * Xbox Game runtime Library
 *  Auth: XSTS tokens per relying party, refreshed before they expire
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#pragma once

#include <windows.h>

#include <cstdint>
#include <functional>
#include <map>
#include <mutex>
#include <optional>
#include <string>

struct CachedToken
{
    std::string token;
    std::string userHash;
    std::string xuid;
    std::string gamertag;
    uint64_t expiresFiletime;
};

uint64_t FiletimeNow();

class TokenCache
{
public:
    // A token valid for more than 5 more minutes, else a new one from fetch (one fetch per RP at a
    // time). If fetch fails, the cached token while it hasn't expired, else fetch's error. force fetches even when
    // the cached token is good. While another caller's fetch is running, a token that hasn't expired yet is returned
    // at once instead of waiting for it (force still waits).
    HRESULT Get( const std::string &rp, const std::function<HRESULT( CachedToken & )> &fetch, CachedToken &out, bool force = false );
    void Put( const std::string &rp, const CachedToken &token );

private:
    struct Slot
    {
        std::mutex lock;      // held across a fetch: one fetch per slot
        std::mutex tokenLock; // guards token only, never held across a fetch
        std::optional<CachedToken> token;
    };
    Slot &SlotFor( const std::string &rp );
    static std::optional<CachedToken> Peek( Slot &slot );

    std::mutex slotsLock_;
    std::map<std::string, Slot> slots_;
};
