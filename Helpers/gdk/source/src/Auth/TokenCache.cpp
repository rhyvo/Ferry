/*
 * Xbox Game runtime Library
 *  Auth: XSTS tokens per relying party, refreshed before they expire
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "TokenCache.h"

static constexpr uint64_t RefreshMargin = 5ULL * 60 * 10000000; // 5 minutes in FILETIME units

uint64_t FiletimeNow()
{
    FILETIME ft;
    GetSystemTimeAsFileTime( &ft );
    return ( (uint64_t)ft.dwHighDateTime << 32 ) | ft.dwLowDateTime;
}

TokenCache::Slot &TokenCache::SlotFor( const std::string &rp )
{
    std::lock_guard guard( slotsLock_ );
    return slots_[rp]; // map nodes never move
}

std::optional<CachedToken> TokenCache::Peek( Slot &slot )
{
    std::lock_guard guard( slot.tokenLock );
    return slot.token;
}

HRESULT TokenCache::Get( const std::string &rp, const std::function<HRESULT( CachedToken & )> &fetch, CachedToken &out, bool force )
{
    Slot &slot = SlotFor( rp );
    std::unique_lock guard( slot.lock, std::try_to_lock );
    if ( !guard.owns_lock() )
    {
        // Someone is fetching. A token that is still valid (even inside the refresh margin) needn't wait for it.
        if ( !force )
        {
            auto cached = Peek( slot );
            if ( cached && cached->expiresFiletime > FiletimeNow() )
            {
                out = *cached;
                return S_OK;
            }
        }
        guard.lock();
    }

    auto cached = Peek( slot );
    if ( !force && cached && cached->expiresFiletime > FiletimeNow() + RefreshMargin )
    {
        out = *cached;
        return S_OK;
    }

    CachedToken fresh{};
    HRESULT hr = fetch( fresh );
    if ( SUCCEEDED( hr ) )
    {
        {
            std::lock_guard tokenGuard( slot.tokenLock );
            slot.token = fresh;
        }
        out = fresh;
        return S_OK;
    }
    if ( cached && cached->expiresFiletime > FiletimeNow() )
    {
        out = *cached;
        return S_OK;
    }
    return hr;
}

void TokenCache::Put( const std::string &rp, const CachedToken &token )
{
    Slot &slot = SlotFor( rp );
    std::lock_guard guard( slot.tokenLock );
    slot.token = token;
}
