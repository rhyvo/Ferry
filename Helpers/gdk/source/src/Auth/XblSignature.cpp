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

#include "XblSignature.h"

#include <algorithm>

static void PutBigEndian( std::vector<uint8_t> &out, uint64_t value, int bytes )
{
    for ( int shift = ( bytes - 1 ) * 8; shift >= 0; shift -= 8 ) out.push_back( (uint8_t)( value >> shift ) );
}

static void PutField( std::vector<uint8_t> &out, std::string_view field )
{
    out.insert( out.end(), field.begin(), field.end() );
    out.push_back( 0 );
}

// Mirrors bol/auth.py _sign_header (hash_input = ver || \0 || ts || \0 || method || \0 || path || \0 || auth || \0 ||
// body || \0) and native5 DeviceAuth_SignRequest, which also upper-cases the method and signs the request target
// (path and query, see XUser.c request_target_from_url). The endpoint policy's extra header values (empty for the
// default Xbox Live policy) would go between authorization and body; none are signed here.
// Neither source truncates the body; maxBody is the signing policy's body limit, chosen by the caller.
std::vector<uint8_t> XblSignaturePayload( uint64_t filetime, std::string_view method, std::string_view pathAndQuery,
                                          std::string_view authorization, std::span<const uint8_t> body, size_t maxBody )
{
    std::vector<uint8_t> out;
    size_t bodySize = std::min( body.size(), maxBody );
    out.reserve( 4 + 1 + 8 + 1 + method.size() + 1 + pathAndQuery.size() + 1 + authorization.size() + 1 + bodySize + 1 );

    PutBigEndian( out, 1, 4 ); // policy version
    out.push_back( 0 );
    PutBigEndian( out, filetime, 8 );
    out.push_back( 0 );
    for ( char c : method ) out.push_back( (uint8_t)( c >= 'a' && c <= 'z' ? c - 'a' + 'A' : c ) );
    out.push_back( 0 );
    PutField( out, pathAndQuery );
    PutField( out, authorization );
    out.insert( out.end(), body.begin(), body.begin() + bodySize );
    out.push_back( 0 );
    return out;
}

// Mirrors bol/auth.py _sign_header's return value and DeviceAuth.c's 76-byte header_blob: standard base64 with padding.
std::string XblSignatureHeader( uint64_t filetime, std::span<const uint8_t, 64> rs )
{
    std::vector<uint8_t> blob;
    blob.reserve( 76 );
    PutBigEndian( blob, 1, 4 );
    PutBigEndian( blob, filetime, 8 );
    blob.insert( blob.end(), rs.begin(), rs.end() );
    return Base64Encode( blob, false );
}

std::string Base64Encode( std::span<const uint8_t> data, bool url )
{
    const char *table = url ? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
                            : "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    for ( size_t i = 0; i < data.size(); i += 3 )
    {
        uint32_t n = data[i] << 16;
        size_t left = data.size() - i;
        if ( left > 1 ) n |= data[i + 1] << 8;
        if ( left > 2 ) n |= data[i + 2];
        out += table[( n >> 18 ) & 63];
        out += table[( n >> 12 ) & 63];
        if ( left > 1 ) out += table[( n >> 6 ) & 63];
        else if ( !url ) out += '=';
        if ( left > 2 ) out += table[n & 63];
        else if ( !url ) out += '=';
    }
    return out;
}
