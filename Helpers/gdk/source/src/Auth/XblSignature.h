/*
 * Xbox Game runtime Library
 *  Auth: Xbox Live request signing ("Signature" header)
 *
 * Format mirrors BedrockOnLinux (MIT) bol/auth.py _sign_header and its
 * third_party/winegdk-native5 0001 patch, DeviceAuth.c DeviceAuth_SignRequest
 * (WineGDK, LGPL-2.1-or-later).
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

#include <cstddef>
#include <cstdint>
#include <span>
#include <string>
#include <string_view>
#include <vector>

// The bytes that are SHA-256 hashed and signed for one request.
std::vector<uint8_t> XblSignaturePayload( uint64_t filetime, std::string_view method, std::string_view pathAndQuery,
                                          std::string_view authorization, std::span<const uint8_t> body, size_t maxBody );

// The "Signature" header value: base64 of [BE int32 1][BE int64 filetime][r||s].
std::string XblSignatureHeader( uint64_t filetime, std::span<const uint8_t, 64> rs );

// Standard base64 with padding, or base64url without padding.
std::string Base64Encode( std::span<const uint8_t> data, bool url );
