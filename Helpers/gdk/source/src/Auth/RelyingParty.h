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

#pragma once

#include <string>
#include <string_view>

inline constexpr std::string_view XboxLiveRelyingParty = "http://xboxlive.com";

std::string RelyingPartyForUrl( std::string_view url );

// achievements.xboxlive.com takes a user-only XSTS token for the Xbox Live RP, not the title-bound
// (SISU) one (patch 0003).
bool IsAchievementsUrl( std::string_view url );
