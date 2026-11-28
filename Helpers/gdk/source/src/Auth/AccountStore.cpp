/*
 * Xbox Game runtime Library
 *  Auth: the signed-in account saved in the prefix
 *
 * account.json: {"msaRefreshToken":"…","proofKeyPath":"…"} (UTF-8). Never logged.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "AccountStore.h"

#include <xgameerr.h>

#include <cstdio>
#include <map>

HRESULT ReadFileBytes( const std::wstring &path, std::vector<uint8_t> &bytes )
{
    HANDLE file = CreateFileW( path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr );
    if ( file == INVALID_HANDLE_VALUE ) return HRESULT_FROM_WIN32( GetLastError() );
    LARGE_INTEGER size;
    HRESULT hr = S_OK;
    DWORD read = 0;
    if ( !GetFileSizeEx( file, &size ) ) hr = HRESULT_FROM_WIN32( GetLastError() );
    else if ( size.QuadPart > 16 * 1024 * 1024 ) hr = HRESULT_FROM_WIN32( ERROR_FILE_TOO_LARGE );
    else
    {
        bytes.resize( (size_t)size.QuadPart );
        if ( !ReadFile( file, bytes.data(), (DWORD)bytes.size(), &read, nullptr ) ) hr = HRESULT_FROM_WIN32( GetLastError() );
        else if ( read != bytes.size() ) hr = HRESULT_FROM_WIN32( ERROR_HANDLE_EOF );
    }
    CloseHandle( file );
    return hr;
}

HRESULT WriteFileReplacing( const std::wstring &path, std::span<const uint8_t> bytes )
{
    std::wstring temp = path + L".tmp";
    HANDLE file = CreateFileW( temp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr );
    if ( file == INVALID_HANDLE_VALUE ) return HRESULT_FROM_WIN32( GetLastError() );
    DWORD written = 0;
    BOOL ok = WriteFile( file, bytes.data(), (DWORD)bytes.size(), &written, nullptr ) && written == bytes.size() &&
              FlushFileBuffers( file );
    DWORD error = GetLastError(); // a short write can leave this 0: still a failure
    HRESULT hr = ok ? S_OK : ( error ? HRESULT_FROM_WIN32( error ) : E_FAIL );
    CloseHandle( file );
    if ( SUCCEEDED( hr ) && !MoveFileExW( temp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH ) )
        hr = HRESULT_FROM_WIN32( GetLastError() );
    if ( FAILED( hr ) ) DeleteFileW( temp.c_str() );
    return hr;
}

static std::string Utf8( const std::wstring &text )
{
    int size = WideCharToMultiByte( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0, nullptr, nullptr );
    std::string out( size, '\0' );
    WideCharToMultiByte( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size, nullptr, nullptr );
    return out;
}

static std::wstring Wide( const std::string &text )
{
    int size = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0 );
    std::wstring out( size, L'\0' );
    MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size );
    return out;
}

static std::string JsonString( const std::string &text )
{
    std::string out = "\"";
    for ( unsigned char c : text )
    {
        if ( c == '"' || c == '\\' ) out += { '\\', (char)c };
        else if ( c < 0x20 )
        {
            char escaped[7];
            snprintf( escaped, sizeof( escaped ), "\\u%04x", c );
            out += escaped;
        }
        else out += (char)c;
    }
    return out + "\"";
}

// A flat object of string values, which is all account.json holds. False on anything else.
static bool ParseFlatJson( std::string_view json, std::map<std::string, std::string> &fields )
{
    size_t i = 0;
    auto skipSpace = [&] { while ( i < json.size() && ( json[i] == ' ' || json[i] == '\t' || json[i] == '\r' || json[i] == '\n' ) ) ++i; };
    auto expect = [&]( char c ) { skipSpace(); return i < json.size() && json[i++] == c; };
    auto string = [&]( std::string &out ) {
        if ( !expect( '"' ) ) return false;
        while ( i < json.size() && json[i] != '"' )
        {
            char c = json[i++];
            if ( c != '\\' ) { out += c; continue; }
            if ( i >= json.size() ) return false;
            switch ( char e = json[i++] )
            {
            case '"': case '\\': case '/': out += e; break;
            case 'n': out += '\n'; break;
            case 't': out += '\t'; break;
            case 'r': out += '\r'; break;
            case 'u':
            {
                if ( i + 4 > json.size() ) return false;
                unsigned code = 0;
                for ( int k = 0; k < 4; ++k )
                {
                    char h = json[i++];
                    code = code * 16 + ( h >= '0' && h <= '9' ? h - '0' : h >= 'a' && h <= 'f' ? h - 'a' + 10 : h >= 'A' && h <= 'F' ? h - 'A' + 10 : 99 );
                }
                if ( code > 0x7f ) return false; // only the control characters JsonString escapes
                out += (char)code;
                break;
            }
            default: return false;
            }
        }
        return i++ < json.size();
    };

    if ( !expect( '{' ) ) return false;
    skipSpace();
    if ( i < json.size() && json[i] == '}' ) return ++i, skipSpace(), i == json.size();
    for ( ;; )
    {
        std::string key, value;
        if ( !string( key ) || !expect( ':' ) || !string( value ) ) return false;
        fields[key] = value;
        skipSpace();
        if ( i < json.size() && json[i] == ',' ) { ++i; continue; }
        if ( !expect( '}' ) ) return false;
        skipSpace();
        return i == json.size();
    }
}

AccountStore::AccountStore( std::wstring dir ) : dir_( std::move( dir ) )
{
    if ( !dir_.empty() && dir_.back() != L'\\' && dir_.back() != L'/' ) dir_ += L'\\';
}

std::wstring AccountStore::DefaultDir()
{
    WCHAR base[MAX_PATH];
    DWORD length = GetEnvironmentVariableW( L"LOCALAPPDATA", base, MAX_PATH );
    if ( !length || length >= MAX_PATH ) return {};
    return std::wstring( base, length ) + L"\\XboxRuntime\\";
}

std::wstring AccountStore::FilePath() const { return dir_ + L"account.json"; }

HRESULT AccountStore::Load( SavedAccount &account ) const
{
    std::vector<uint8_t> bytes;
    std::map<std::string, std::string> fields;
    if ( dir_.empty() || FAILED( ReadFileBytes( FilePath(), bytes ) ) ||
         !ParseFlatJson( std::string_view( (const char *)bytes.data(), bytes.size() ), fields ) ||
         fields["msaRefreshToken"].empty() )
        return E_GAMEUSER_NO_DEFAULT_USER;
    account.msaRefreshToken = fields["msaRefreshToken"];
    account.proofKeyPath = Wide( fields["proofKeyPath"] );
    return S_OK;
}

HRESULT AccountStore::Save( const SavedAccount &account ) const
{
    if ( dir_.empty() ) return E_UNEXPECTED;
    if ( !CreateDirectoryW( dir_.c_str(), nullptr ) && GetLastError() != ERROR_ALREADY_EXISTS )
        return HRESULT_FROM_WIN32( GetLastError() );
    std::string json = "{\"msaRefreshToken\":" + JsonString( account.msaRefreshToken ) +
                       ",\"proofKeyPath\":" + JsonString( Utf8( account.proofKeyPath ) ) + "}";
    return WriteFileReplacing( FilePath(), std::span( (const uint8_t *)json.data(), json.size() ) );
}

HRESULT AccountStore::Clear() const
{
    if ( dir_.empty() ) return S_OK;
    if ( !DeleteFileW( FilePath().c_str() ) && GetLastError() != ERROR_FILE_NOT_FOUND && GetLastError() != ERROR_PATH_NOT_FOUND )
        return HRESULT_FROM_WIN32( GetLastError() );
    return S_OK;
}
