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

#pragma once

#include <string>
#include <string_view>

struct GameConfig
{
    std::wstring msaAppId;
    std::wstring titleId;
};

// True when both <MSAAppId> and <TitleId> are present.
bool ParseGameConfig( std::string_view xml, GameConfig &config );
// MicrosoftGame.config beside the running exe, or Minecraft's values (logged) when it can't be used.
GameConfig LoadGameConfigBesideExe();
