/*
 * Xbox Game runtime Library
 *  Auth: the device's ECDSA P-256 proof-of-possession key
 *
 * JWK format mirrors WineGDK DeviceAuth.c DeviceAuth_GetProofKeyJson (LGPL-2.1-or-later), as
 * shipped by BedrockOnLinux (MIT) third_party/winegdk-native5; the key is kept as a
 * BCRYPT_ECCPRIVATE_BLOB, as that DeviceAuth.c persists it.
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

#include <windows.h>

#include <array>
#include <cstdint>
#include <memory>
#include <span>
#include <string>
#include <vector>

class ProofKey
{
public:
    static HRESULT Create( ProofKey &key );
    static HRESULT Load( const std::wstring &path, ProofKey &key );
    HRESULT Save( const std::wstring &path ) const;

    std::string JwkJson() const;
    // SHA-256 of data, then ECDSA P-256; rs is r||s (32 bytes each, big-endian).
    HRESULT Sign( std::span<const uint8_t> data, std::array<uint8_t, 64> &rs ) const;
    // BCRYPT_ECCPUBLIC_BLOB of the key.
    std::vector<uint8_t> PublicBlob() const;

private:
    HRESULT Import( std::vector<uint8_t> privateBlob );

    std::shared_ptr<void> key_;
    std::vector<uint8_t> privateBlob_;
};
