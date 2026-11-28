/*
 * Xbox Game runtime Library
 *  Auth: the signed-in account saved in the prefix
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#pragma once

#include <windows.h>

#include <span>
#include <string>
#include <vector>

struct SavedAccount
{
    std::string msaRefreshToken;
    std::wstring proofKeyPath;
};

class AccountStore
{
public:
    explicit AccountStore( std::wstring dir = DefaultDir() );
    // %LOCALAPPDATA%\XboxRuntime\ .
    static std::wstring DefaultDir();

    // Missing or unreadable file -> E_GAMEUSER_NO_DEFAULT_USER.
    HRESULT Load( SavedAccount &account ) const;
    HRESULT Save( const SavedAccount &account ) const;
    HRESULT Clear() const;
    std::wstring FilePath() const;
    // The folder (ends in a backslash; empty when %LOCALAPPDATA% is unknown).
    std::wstring Dir() const { return dir_; }

private:
    std::wstring dir_;
};

HRESULT ReadFileBytes( const std::wstring &path, std::vector<uint8_t> &bytes );
// Writes a temp file beside path, then renames it over path.
HRESULT WriteFileReplacing( const std::wstring &path, std::span<const uint8_t> bytes );
