/*
 * Xbox Game runtime Library
 *  Full-screen nudge: the watcher thread. See FullScreenNudge.h.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include "FullScreenNudge.h"

#include <atomic>
#include <map>
#include <private/logging.h>

static constexpr DWORD pollMs = 100;
// A first start can spend minutes on updates and shaders before its window is full screen. Later than this the game has
// been drawing for long, and the player went full screen themselves.
static constexpr ULONGLONG giveUpMs = 5 * 60 * 1000;

static WindowLook LookAt( HWND window )
{
    RECT client;
    POINT origin = {};
    MONITORINFO monitor = { .cbSize = sizeof( monitor ) };

    // Window and monitor in the window's own units, whatever DPI awareness the process and its threads have: one unit
    // is then one pixel of the size the game sees.
    SetThreadDpiAwarenessContext( GetWindowDpiAwarenessContext( window ) );
    if ( !IsWindowVisible( window ) || IsIconic( window ) || !GetClientRect( window, &client ) ||
         client.right < 200 || client.bottom < 200 || !ClientToScreen( window, &origin ) ||
         !GetMonitorInfoW( MonitorFromWindow( window, MONITOR_DEFAULTTONEAREST ), &monitor ) )
        return WindowLook::Away;
    OffsetRect( &client, origin.x, origin.y );
    return EqualRect( &client, &monitor.rcMonitor ) ? WindowLook::FullScreen : WindowLook::Windowed;
}

// The window's thread takes messages now. Sent messages arrive in order, so what was sent to it before is done too.
static bool Answers( HWND window )
{
    DWORD_PTR result;
    return SendMessageTimeoutW( window, WM_NULL, 0, 0, SMTO_NORMAL, pollMs, &result ) != 0;
}

// Waits until a size change sent to the window has happened, or the window is gone. A minimized window has another size
// for now and comes back with the one it had. In this order: it may be minimized while it's being asked.
static void Settle( HWND window )
{
    while ( IsWindow( window ) && ( !Answers( window ) || IsIconic( window ) ) )
        Sleep( pollMs );
}

// One pixel taller and back. Not shorter: the Mac's menu bar would show for a moment.
static bool Nudge( HWND window )
{
    // Async, so a busy game never waits for this thread or this thread for it.
    constexpr UINT flags = SWP_ASYNCWINDOWPOS | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE;
    RECT rect;

    // A busy thread would only see both changes at once, later, perhaps after changing the size itself: try again at
    // the next look.
    if ( !Answers( window ) || LookAt( window ) != WindowLook::FullScreen || !GetWindowRect( window, &rect ) )
        return false;
    const int width = rect.right - rect.left, height = rect.bottom - rect.top;
    if ( !SetWindowPos( window, nullptr, 0, 0, width, height + 1, flags ) ) return false;
    INFO( "window %p went full screen: one pixel taller and back, so the game draws at the new size.\n", window );

    Settle( window );
    Sleep( pollMs );  // the game draws at that size
    Settle( window ); // and may have been busy, then changed the size itself: any other size is its own
    if ( GetWindowRect( window, &rect ) && rect.right - rect.left == width && rect.bottom - rect.top == height + 1 )
    {
        SetWindowPos( window, nullptr, 0, 0, width, height, flags );
        Settle( window ); // or the next look would take it for a window that left full screen
    }
    return true;
}

static BOOL CALLBACK AddWindow( HWND window, LPARAM watches )
{
    DWORD process = 0;
    GetWindowThreadProcessId( window, &process );
    if ( process == GetCurrentProcessId() && !GetWindow( window, GW_OWNER ) )
        ( (std::map<HWND, FullScreenWatch> *)watches )->try_emplace( window );
    return TRUE;
}

static void WatchWindows()
{
    std::map<HWND, FullScreenWatch> watches;
    const ULONGLONG start = GetTickCount64();

    for ( bool waiting = false; waiting || GetTickCount64() - start < giveUpMs; Sleep( pollMs ) )
    {
        std::erase_if( watches, []( const auto &entry ) { return !IsWindow( entry.first ); } );
        EnumWindows( AddWindow, (LPARAM)&watches );
        waiting = false;
        for ( auto &[window, watch] : watches )
        {
            if ( watch.Due( LookAt( window ), GetTickCount64() ) && Nudge( window ) && watch.Nudged( GetTickCount64() ) )
                return;
            waiting |= watch.Waiting();
        }
    }
}

static DWORD WINAPI WatchThread( void *module )
{
    WatchWindows();
    FreeLibraryAndExitThread( (HMODULE)module, 0 );
}

void StartFullScreenNudge()
{
    static std::atomic_flag started;
    HMODULE module;

    if ( started.test_and_set() ) return;
    // The thread holds the DLL, in case the game lets go of it first.
    if ( !GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (LPCWSTR)WatchThread, &module ) ) return;
    if ( HANDLE thread = CreateThread( nullptr, 0, WatchThread, module, 0, nullptr ) )
        CloseHandle( thread );
    else
        FreeLibrary( module );
}
