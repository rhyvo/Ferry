/*
 * Xbox Game runtime Library
 *  Auth: which XSTS relying party a request URL needs
 *
 * Host rules ported from BedrockOnLinux (MIT) third_party/winegdk-native5 patches 0001
 * (XUser.c url_host_matches / resolve_relying_party_for_url) and 0003 (achievements host),
 * which modify WineGDK (LGPL-2.1-or-later).
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 * Portions derived from WineGDK (LGPL-2.1-or-later), written by Weather; see LICENSES/LGPL-2.1.txt.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "RelyingParty.h"

#include <windows.h>
#include <private/logging.h>

#include <mutex>
#include <set>

static char Lower( char c ) { return c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c; }

static bool EqualNoCase( std::string_view a, std::string_view b )
{
    if ( a.size() != b.size() ) return false;
    for ( size_t i = 0; i < a.size(); ++i )
        if ( Lower( a[i] ) != Lower( b[i] ) ) return false;
    return true;
}

// Mirrors native5 url_host_matches: the authority after "://" up to /?#, without userinfo and port.
static std::string_view HostOf( std::string_view url )
{
    size_t scheme = url.find( "://" );
    if ( scheme == std::string_view::npos ) return {};
    std::string_view host = url.substr( scheme + 3 );
    host = host.substr( 0, host.find_first_of( "/?#" ) );
    if ( size_t at = host.find( '@' ); at != std::string_view::npos ) host = host.substr( at + 1 );
    if ( !host.empty() && host[0] == '[' )
    {
        if ( size_t close = host.find( ']' ); close != std::string_view::npos ) host = host.substr( 0, close + 1 );
    }
    else
        host = host.substr( 0, host.find( ':' ) );
    return host;
}

static bool HostMatches( std::string_view host, std::string_view expected, bool allowSubdomains )
{
    if ( EqualNoCase( host, expected ) ) return true;
    return allowSubdomains && host.size() > expected.size() && host[host.size() - expected.size() - 1] == '.' &&
           EqualNoCase( host.substr( host.size() - expected.size() ), expected );
}

// Mirrors native5 resolve_relying_party_for_url. Order matters: the licensing hosts end in xboxlive.com.
std::string RelyingPartyForUrl( std::string_view url )
{
    std::string_view host = HostOf( url );

    if ( HostMatches( host, "collections.mp.microsoft.com", false ) || HostMatches( host, "purchase.mp.microsoft.com", false ) ||
         HostMatches( host, "displaycatalog.mp.microsoft.com", false ) || HostMatches( host, "inventory.xboxlive.com", false ) ||
         HostMatches( host, "licensing.xboxlive.com", false ) )
        return "http://licensing.xboxlive.com";

    if ( HostMatches( host, "playfabapi.com", true ) ) return "https://b980a380.minecraft.playfabapi.com/";

    if ( HostMatches( host, "multiplayer.minecraft.net", true ) ) return "https://multiplayer.minecraft.net/";

    // Realms moved its API to minecraft-services.net but still validates the pocket.realms audience.
    if ( HostMatches( host, "pocket.realms.minecraft.net", false ) ||
         HostMatches( host, "bedrock.frontend.realms.minecraft-services.net", false ) ||
         HostMatches( host, "bedrock.frontendlegacy.realms.minecraft-services.net", false ) )
        return "https://pocket.realms.minecraft.net/";

    // Friends/Social/Profile and any other Xbox Live edge. Anything else is logged once per host (host only:
    // the path and query can carry credentials).
    if ( !HostMatches( host, "xboxlive.com", true ) )
    {
        static std::mutex lock;
        static std::set<std::string, std::less<>> seen;
        std::lock_guard guard( lock );
        if ( seen.emplace( host ).second )
            INFO( "no relying-party rule for host \"%.*s\", using %s\n", (int)host.size(), host.data(),
                  std::string( XboxLiveRelyingParty ).c_str() );
    }
    return std::string( XboxLiveRelyingParty );
}

// Mirrors patch 0003: url_host_matches( url, "achievements.xboxlive.com", FALSE ).
bool IsAchievementsUrl( std::string_view url )
{
    return HostMatches( HostOf( url ), "achievements.xboxlive.com", false );
}
