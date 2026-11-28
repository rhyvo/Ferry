/*
 * Xbox Game runtime Library
 *  Auth: title identity from MicrosoftGame.config
 *
 * Element parsing mirrors BedrockOnLinux (MIT) third_party/winegdk-native5 0001 patch,
 * XGame.c get_element_text / parse_game_config (WineGDK, LGPL-2.1-or-later).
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

#include "GameConfig.h"
#include "AccountStore.h"

#include <windows.h>
#include <private/logging.h>

static bool Space( char c ) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

// Mirrors get_element_text: <Tag> with nothing but whitespace before '>', text up to </Tag>, trimmed.
static bool ElementText( std::string_view xml, std::string_view tag, std::wstring &value )
{
    std::string open = "<" + std::string( tag ), close = "</" + std::string( tag ) + ">";
    for ( size_t at = xml.find( open ); at != std::string_view::npos; at = xml.find( open, at + 1 ) )
    {
        size_t after = at + open.size();
        if ( after >= xml.size() || ( xml[after] != '>' && !Space( xml[after] ) ) ) continue;
        size_t openEnd = xml.find( '>', after );
        if ( openEnd == std::string_view::npos || xml[openEnd - 1] == '/' ) return false;
        size_t end = xml.find( close, openEnd + 1 );
        if ( end == std::string_view::npos ) return false;
        std::string_view text = xml.substr( openEnd + 1, end - openEnd - 1 );
        while ( !text.empty() && Space( text.front() ) ) text.remove_prefix( 1 );
        while ( !text.empty() && Space( text.back() ) ) text.remove_suffix( 1 );
        if ( text.empty() ) return false;
        value.assign( text.begin(), text.end() ); // the ids are ASCII
        return true;
    }
    return false;
}

bool ParseGameConfig( std::string_view xml, GameConfig &config )
{
    GameConfig parsed;
    if ( !ElementText( xml, "MSAAppId", parsed.msaAppId ) || !ElementText( xml, "TitleId", parsed.titleId ) ) return false;
    config = std::move( parsed );
    return true;
}

GameConfig LoadGameConfigBesideExe()
{
    // Minecraft for Windows, as in BedrockOnLinux's native5 0001 patch, tests/xgameruntime.c setup_test_game_config.
    GameConfig config{ L"0000000040159362", L"35760C07" };

    WCHAR exe[MAX_PATH];
    DWORD length = GetModuleFileNameW( nullptr, exe, MAX_PATH );
    std::wstring path( exe, length < MAX_PATH ? length : 0 );
    size_t slash = path.find_last_of( L"\\/" );
    // The file system (Windows, and Wine's view of macOS) matches the name case-insensitively.
    if ( slash != std::wstring::npos ) path = path.substr( 0, slash + 1 ) + L"MicrosoftGame.config";

    std::vector<uint8_t> bytes;
    if ( slash != std::wstring::npos && SUCCEEDED( ReadFileBytes( path, bytes ) ) &&
         ParseGameConfig( std::string_view( (const char *)bytes.data(), bytes.size() ), config ) )
        INFO( "MicrosoftGame.config: MSAAppId %ls, TitleId %ls\n", config.msaAppId.c_str(), config.titleId.c_str() );
    else
        WARN( "no MSAAppId/TitleId from MicrosoftGame.config beside the exe; using Minecraft's (MSAAppId %ls, TitleId %ls)\n",
              config.msaAppId.c_str(), config.titleId.c_str() );
    return config;
}
