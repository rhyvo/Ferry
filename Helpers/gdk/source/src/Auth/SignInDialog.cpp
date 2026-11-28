/*
 * Xbox Game runtime Library
 *  Auth: the sign-in window (Microsoft account device code)
 *
 * Plain Win32. The window lives on a thread of its own with its own message loop; the caller's thread fetches the
 * code and polls Microsoft (blocking HTTPS), and talks to the window only through posted messages. The code is shown
 * in the window and written once to stdout; the log only says "sign-in code shown".
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "SignInDialog.h"

#include <private/logging.h>
#include <shellapi.h>

#include <cctype>
#include <cstdio>
#include <memory>
#include <mutex>
#include <thread>

namespace
{
enum : UINT
{
    WM_SIGNIN_UPDATE = WM_APP + 1, // the texts in Dialog changed
    WM_SIGNIN_OPEN_BROWSER,
    WM_SIGNIN_DONE, // signed in or gave up: close without counting as a cancel
};
enum : int { IdOpenBrowser = 1, IdCancel = 2 };

struct Dialog
{
    HWND owner = nullptr;
    HANDLE external = nullptr; // the caller's cancel event, or null
    HANDLE ready = CreateEventW( nullptr, TRUE, FALSE, nullptr );     // the UI thread made (or failed to make) the window
    HANDLE cancelled = CreateEventW( nullptr, TRUE, FALSE, nullptr ); // Cancel or close
    HWND window = nullptr;
    DWORD createError = 0;
    bool closedByWorker = false; // UI thread only: WM_SIGNIN_DONE closed the window

    std::mutex lock; // the texts below
    std::wstring hint, code, status;
    std::string url;

    HWND hintLabel = nullptr, codeLabel = nullptr, statusLabel = nullptr, browserButton = nullptr;
    HFONT bigFont = nullptr;

    ~Dialog()
    {
        CloseHandle( ready );
        CloseHandle( cancelled );
        if ( bigFont ) DeleteObject( bigFont );
    }
};

std::function<void( const std::string & )> openBrowserForTests;

std::wstring Wide( const std::string &text )
{
    int size = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0 );
    std::wstring out( size, L'\0' );
    MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size );
    return out;
}

// Lower-case host of an absolute URL (no userinfo, no port).
std::string HostOf( std::string_view url )
{
    size_t scheme = url.find( "://" );
    if ( scheme == std::string_view::npos ) return {};
    std::string_view authority = url.substr( scheme + 3 );
    authority = authority.substr( 0, authority.find_first_of( "/?#" ) );
    if ( size_t at = authority.rfind( '@' ); at != std::string_view::npos ) authority = authority.substr( at + 1 );
    authority = authority.substr( 0, authority.find( ':' ) );
    std::string host( authority );
    for ( char &c : host ) c = (char)tolower( (unsigned char)c );
    return host;
}

void OpenBrowser( const std::string &url )
{
    if ( !IsMicrosoftSignInUrl( url ) )
    {
        WARN( "not opening the browser: the sign-in page is on %s, not a Microsoft host\n", HostOf( url ).c_str() );
        return;
    }
    if ( openBrowserForTests ) return openBrowserForTests( url );
    ShellExecuteA( nullptr, "open", url.c_str(), nullptr, nullptr, SW_SHOWNORMAL );
}

LRESULT CALLBACK WindowProc( HWND window, UINT message, WPARAM wparam, LPARAM lparam )
{
    if ( message == WM_NCCREATE )
        SetWindowLongPtrW( window, GWLP_USERDATA, (LONG_PTR)( (CREATESTRUCTW *)lparam )->lpCreateParams );
    auto *d = (Dialog *)GetWindowLongPtrW( window, GWLP_USERDATA );
    if ( !d ) return DefWindowProcW( window, message, wparam, lparam );

    switch ( message )
    {
    case WM_CREATE:
    {
        HINSTANCE instance = ( (CREATESTRUCTW *)lparam )->hInstance;
        HFONT normal = (HFONT)GetStockObject( DEFAULT_GUI_FONT );
        auto make = [&]( const wchar_t *type, const wchar_t *text, DWORD style, int x, int y, int w, int h, int id ) {
            HWND control = CreateWindowExW( 0, type, text, WS_CHILD | WS_VISIBLE | style, x, y, w, h, window, (HMENU)(INT_PTR)id,
                                            instance, nullptr );
            SendMessageW( control, WM_SETFONT, (WPARAM)normal, FALSE );
            return control;
        };
        d->hintLabel = make( L"STATIC", L"Getting a sign-in code\x2026", SS_LEFT, 16, 14, 408, 36, 0 );
        d->codeLabel = make( L"STATIC", L"", SS_CENTER, 16, 56, 408, 56, 0 );
        d->statusLabel = make( L"STATIC", L"", SS_LEFT, 16, 120, 408, 36, 0 );
        d->browserButton = make( L"BUTTON", L"Open browser", WS_TABSTOP | BS_DEFPUSHBUTTON | WS_DISABLED, 196, 170, 110, 28, IdOpenBrowser );
        make( L"BUTTON", L"Cancel", WS_TABSTOP | BS_PUSHBUTTON, 314, 170, 110, 28, IdCancel );
        d->bigFont = CreateFontW( -40, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
                                  DEFAULT_QUALITY, FIXED_PITCH | FF_MODERN, L"Consolas" );
        if ( d->bigFont ) SendMessageW( d->codeLabel, WM_SETFONT, (WPARAM)d->bigFont, FALSE );
        return 0;
    }
    case WM_SIGNIN_UPDATE:
    {
        std::lock_guard guard( d->lock );
        SetWindowTextW( d->hintLabel, d->hint.c_str() );
        SetWindowTextW( d->codeLabel, d->code.c_str() );
        SetWindowTextW( d->statusLabel, d->status.c_str() );
        EnableWindow( d->browserButton, !d->url.empty() );
        return 0;
    }
    case WM_SIGNIN_OPEN_BROWSER:
    case WM_COMMAND:
        if ( message == WM_COMMAND && LOWORD( wparam ) == IdCancel ) return SendMessageW( window, WM_CLOSE, 0, 0 );
        if ( message == WM_SIGNIN_OPEN_BROWSER || LOWORD( wparam ) == IdOpenBrowser )
        {
            std::string url;
            {
                std::lock_guard guard( d->lock );
                url = d->url;
            }
            OpenBrowser( url );
        }
        return 0;
    case WM_CLOSE:
        SetEvent( d->cancelled );
        DestroyWindow( window );
        return 0;
    case WM_SIGNIN_DONE:
        d->closedByWorker = true;
        DestroyWindow( window );
        return 0;
    case WM_DESTROY:
        PostQuitMessage( 0 );
        return 0;
    }
    return DefWindowProcW( window, message, wparam, lparam );
}

void UiThread( Dialog *d )
{
    HINSTANCE instance = GetModuleHandleW( nullptr );
    WNDCLASSEXW type{ sizeof( type ) };
    type.lpfnWndProc = WindowProc;
    type.hInstance = instance;
    type.hCursor = LoadCursorW( nullptr, (LPCWSTR)IDC_ARROW );
    type.hbrBackground = (HBRUSH)( COLOR_BTNFACE + 1 );
    type.lpszClassName = SignInWindowClass;
    RegisterClassExW( &type ); // fails harmlessly when already registered

    RECT size{ 0, 0, 440, 212 };
    DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU;
    AdjustWindowRectEx( &size, style, FALSE, WS_EX_TOPMOST );
    d->window = CreateWindowExW( WS_EX_TOPMOST, SignInWindowClass, L"Sign in to Xbox", style, CW_USEDEFAULT, CW_USEDEFAULT,
                                 size.right - size.left, size.bottom - size.top, d->owner, nullptr, instance, d );
    if ( !d->window )
    {
        d->createError = GetLastError();
        SetEvent( d->ready );
        return;
    }
    ShowWindow( d->window, SW_SHOWNORMAL );
    SetForegroundWindow( d->window );
    SetEvent( d->ready );

    HANDLE external = d->external;
    for ( bool quit = false; !quit; )
    {
        DWORD waits = external ? 1 : 0;
        if ( MsgWaitForMultipleObjects( waits, &external, FALSE, INFINITE, QS_ALLINPUT ) == WAIT_OBJECT_0 && waits )
        {
            external = nullptr;
            SendMessageW( d->window, WM_CLOSE, 0, 0 ); // the game cancelled: as if the player pressed Cancel
        }
        MSG msg;
        while ( !quit && PeekMessageW( &msg, nullptr, 0, 0, PM_REMOVE ) )
        {
            if ( msg.message == WM_QUIT ) quit = true;
            else if ( !IsDialogMessageW( d->window, &msg ) )
            {
                TranslateMessage( &msg );
                DispatchMessageW( &msg );
            }
        }
    }
    // However the window went (not just WM_CLOSE), the worker must not keep polling or waiting for it.
    if ( !d->closedByWorker ) SetEvent( d->cancelled );
}

void StdoutLine( const std::string &text )
{
    DWORD written;
    HANDLE out = GetStdHandle( STD_OUTPUT_HANDLE );
    if ( out && out != INVALID_HANDLE_VALUE ) WriteFile( out, text.data(), (DWORD)text.size(), &written, nullptr );
}

HRESULT SignIn( XblSession &session, Dialog &d )
{
    auto isCancelled = [&] { return WaitForSingleObject( d.cancelled, 0 ) == WAIT_OBJECT_0; };
    auto show = [&]( const std::wstring &hint, const std::wstring &code, const std::wstring &status ) {
        {
            std::lock_guard guard( d.lock );
            d.hint = hint, d.code = code, d.status = status;
        }
        PostMessageW( d.window, WM_SIGNIN_UPDATE, 0, 0 );
    };
    // An error: its one-line reason stays in the window until the player closes it.
    auto fail = [&]( HRESULT hr, const wchar_t *reason ) {
        if ( isCancelled() ) return E_ABORT;
        WARN( "sign-in window: %ls (%#lx)\n", reason, hr );
        wchar_t line[160];
        swprintf( line, 160, L"%ls (error 0x%08lX).", reason, (unsigned long)hr );
        {
            std::lock_guard guard( d.lock );
            d.status = line;
        }
        PostMessageW( d.window, WM_SIGNIN_UPDATE, 0, 0 );
        WaitForSingleObject( d.cancelled, INFINITE );
        return hr;
    };

    DeviceCode code{};
    HRESULT hr = MsaDeviceCodeStart( code );
    if ( isCancelled() ) return E_ABORT;
    if ( FAILED( hr ) ) return fail( hr, L"Couldn't get a sign-in code. Check the internet connection and try again" );

    {
        std::lock_guard guard( d.lock );
        d.url = code.verificationUri;
    }
    show( L"Go to " + Wide( code.verificationUri ) + L" and enter this code:", Wide( code.userCode ), L"Waiting for you to sign in\x2026" );
    INFO( "sign-in code shown\n" );
    StdoutLine( "Go to " + code.verificationUri + " and enter " + code.userCode + "\n" );
    PostMessageW( d.window, WM_SIGNIN_OPEN_BROWSER, 0, 0 ); // once, so a window hidden behind the game still works

    std::string refreshToken, accessToken;
    do
    {
        if ( WaitForSingleObject( d.cancelled, (DWORD)code.intervalSec * 1000 ) == WAIT_OBJECT_0 ) return E_ABORT;
        hr = MsaDeviceCodePoll( code, refreshToken, accessToken, d.cancelled );
    } while ( hr == E_PENDING );
    if ( isCancelled() ) return E_ABORT;
    if ( hr == E_ABORT )
    {
        INFO( "sign-in code expired or was declined\n" );
        PostMessageW( d.window, WM_SIGNIN_DONE, 0, 0 );
        return E_ABORT;
    }
    if ( FAILED( hr ) ) return fail( hr, L"Microsoft didn't accept the sign-in" );

    show( L"Signed in to your Microsoft account.", L"", L"Signing in to Xbox\x2026" );
    hr = session.SignInWithMsaAccessToken( accessToken );
    if ( FAILED( hr ) ) return fail( hr, L"Xbox sign-in failed. Does this account have an Xbox profile?" );
    if ( isCancelled() ) return E_ABORT;
    if ( FAILED( session.SaveAccount( refreshToken ) ) ) WARN( "could not save the sign-in; the next start will ask again\n" );
    PostMessageW( d.window, WM_SIGNIN_DONE, 0, 0 );
    return S_OK;
}
} // namespace

bool IsMicrosoftSignInUrl( std::string_view url )
{
    if ( url.rfind( "https://", 0 ) != 0 ) return false;
    std::string host = HostOf( url );
    auto is = [&]( std::string_view domain ) {
        return host == domain || ( host.size() > domain.size() && host.ends_with( domain ) && host[host.size() - domain.size() - 1] == '.' );
    };
    return is( "microsoft.com" ) || is( "live.com" );
}

HRESULT RunSignInDialog( XblSession &session, HWND ownerOrNull, HANDLE cancelEvent )
{
    auto d = std::make_unique<Dialog>();
    d->owner = ownerOrNull;
    d->external = cancelEvent;
    std::thread ui( UiThread, d.get() );
    WaitForSingleObject( d->ready, INFINITE );
    HRESULT hr = d->window ? SignIn( session, *d ) : d->createError ? HRESULT_FROM_WIN32( d->createError ) : E_FAIL;
    if ( !d->window ) WARN( "could not open the sign-in window (%#lx)\n", hr );
    ui.join(); // the window is gone once its message loop ends
    return hr;
}

void SetOpenBrowserForTests( std::function<void( const std::string &url )> open ) { openBrowserForTests = std::move( open ); }
