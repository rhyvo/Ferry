/*
 * Xbox Game runtime Library
 *  Auth: the sign-in window (Microsoft account device code)
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#pragma once

#include <windows.h>

#include "XblAuth.h"

#include <functional>
#include <string>
#include <string_view>

inline constexpr wchar_t SignInWindowClass[] = L"XboxRuntimeSignInWindow";

// Blocking. Shows a top-level window (on its own thread, with its own message loop) with the device code, "Open
// browser" and "Cancel", opens the browser once by itself, then waits for the player to enter the code.
// S_OK: session is signed in and the account saved. E_ABORT: cancelled, closed or the code expired. Any other
// HRESULT: an error, whose one-line reason stayed in the window until the player closed it.
// cancelEvent (optional): setting it closes the window as Cancel does (the game cancelled its async call).
HRESULT RunSignInDialog( XblSession &session, HWND ownerOrNull, HANDLE cancelEvent = nullptr );

// Whether the browser may be opened on url: https on microsoft.com, live.com or a subdomain of either.
bool IsMicrosoftSignInUrl( std::string_view url );

// Tests only: called instead of opening the browser; an empty function restores ShellExecute.
void SetOpenBrowserForTests( std::function<void( const std::string &url )> open );
