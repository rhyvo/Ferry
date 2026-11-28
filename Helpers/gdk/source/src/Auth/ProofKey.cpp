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

#include "ProofKey.h"
#include "AccountStore.h"
#include "XblSignature.h"

#include <bcrypt.h>

static constexpr size_t CoordSize = 32;

static BCRYPT_ALG_HANDLE Algorithm( LPCWSTR name )
{
    BCRYPT_ALG_HANDLE alg = nullptr;
    return BCryptOpenAlgorithmProvider( &alg, name, nullptr, 0 ) ? nullptr : alg;
}

static BCRYPT_ALG_HANDLE Ecdsa()
{
    static BCRYPT_ALG_HANDLE alg = Algorithm( BCRYPT_ECDSA_P256_ALGORITHM );
    return alg;
}

static BCRYPT_ALG_HANDLE Sha256()
{
    static BCRYPT_ALG_HANDLE alg = Algorithm( BCRYPT_SHA256_ALGORITHM );
    return alg;
}

static HRESULT Exported( BCRYPT_KEY_HANDLE key, LPCWSTR type, std::vector<uint8_t> &blob )
{
    ULONG size = 0;
    NTSTATUS status = BCryptExportKey( key, nullptr, type, nullptr, 0, &size, 0 );
    if ( status ) return HRESULT_FROM_NT( status );
    blob.resize( size );
    status = BCryptExportKey( key, nullptr, type, blob.data(), size, &size, 0 );
    blob.resize( size );
    return HRESULT_FROM_NT( status );
}

HRESULT ProofKey::Create( ProofKey &key )
{
    BCRYPT_KEY_HANDLE handle = nullptr;
    if ( !Ecdsa() ) return E_FAIL;
    NTSTATUS status = BCryptGenerateKeyPair( Ecdsa(), &handle, 256, 0 );
    if ( !status ) status = BCryptFinalizeKeyPair( handle, 0 );
    if ( status )
    {
        if ( handle ) BCryptDestroyKey( handle );
        return HRESULT_FROM_NT( status );
    }
    std::vector<uint8_t> blob;
    HRESULT hr = Exported( handle, BCRYPT_ECCPRIVATE_BLOB, blob );
    BCryptDestroyKey( handle );
    return FAILED( hr ) ? hr : key.Import( std::move( blob ) );
}

HRESULT ProofKey::Import( std::vector<uint8_t> privateBlob )
{
    BCRYPT_KEY_HANDLE handle = nullptr;
    if ( !Ecdsa() ) return E_FAIL;
    if ( privateBlob.size() != sizeof( BCRYPT_ECCKEY_BLOB ) + 3 * CoordSize ) return HRESULT_FROM_WIN32( ERROR_INVALID_DATA );
    NTSTATUS status = BCryptImportKeyPair( Ecdsa(), nullptr, BCRYPT_ECCPRIVATE_BLOB, &handle, privateBlob.data(),
                                           (ULONG)privateBlob.size(), 0 );
    if ( status ) return HRESULT_FROM_NT( status );
    key_ = std::shared_ptr<void>( handle, []( void *h ) { BCryptDestroyKey( h ); } );
    privateBlob_ = std::move( privateBlob );
    return S_OK;
}

HRESULT ProofKey::Load( const std::wstring &path, ProofKey &key )
{
    std::vector<uint8_t> blob;
    HRESULT hr = ReadFileBytes( path, blob );
    return FAILED( hr ) ? hr : key.Import( std::move( blob ) );
}

HRESULT ProofKey::Save( const std::wstring &path ) const
{
    if ( !key_ ) return E_FAIL;
    return WriteFileReplacing( path, privateBlob_ );
}

// BCRYPT_ECCPUBLIC_BLOB is the private blob's header and X, Y (without d), with the public magic.
std::vector<uint8_t> ProofKey::PublicBlob() const
{
    if ( !key_ ) return {};
    std::vector<uint8_t> blob( privateBlob_.begin(), privateBlob_.begin() + sizeof( BCRYPT_ECCKEY_BLOB ) + 2 * CoordSize );
    reinterpret_cast<BCRYPT_ECCKEY_BLOB *>( blob.data() )->dwMagic = BCRYPT_ECDSA_PUBLIC_P256_MAGIC;
    return blob;
}

// Mirrors DeviceAuth_GetProofKeyJson: {"kty":"EC","alg":"ES256","crv":"P-256","use":"sig","x":…,"y":…}, base64url
// without padding.
std::string ProofKey::JwkJson() const
{
    if ( !key_ ) return {};
    std::span<const uint8_t> coords( privateBlob_.data() + sizeof( BCRYPT_ECCKEY_BLOB ), 2 * CoordSize );
    return "{\"kty\":\"EC\",\"alg\":\"ES256\",\"crv\":\"P-256\",\"use\":\"sig\",\"x\":\"" +
           Base64Encode( coords.first( CoordSize ), true ) + "\",\"y\":\"" + Base64Encode( coords.last( CoordSize ), true ) +
           "\"}";
}

HRESULT ProofKey::Sign( std::span<const uint8_t> data, std::array<uint8_t, 64> &rs ) const
{
    uint8_t hash[32];
    ULONG size = 0;
    if ( !key_ || !Sha256() ) return E_FAIL;
    NTSTATUS status = BCryptHash( Sha256(), nullptr, 0, (PUCHAR)data.data(), (ULONG)data.size(), hash, sizeof( hash ) );
    if ( !status )
        status = BCryptSignHash( key_.get(), nullptr, hash, sizeof( hash ), rs.data(), (ULONG)rs.size(), &size, 0 );
    if ( status ) return HRESULT_FROM_NT( status );
    return size == rs.size() ? S_OK : E_FAIL;
}
