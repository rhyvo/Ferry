/*
 * Xbox Game runtime Library
 *  fullscreentest: the full-screen nudge (src/FullScreenNudge.cpp), run by Tests/engine/fullscreen-nudge.sh.
 *
 *  fullscreentest.exe                 only when a nudge is due: made-up times, no window, no DLL
 *  fullscreentest.exe <dll>           that, and every case below at once, each in a process of its own (about 15 s)
 *  fullscreentest.exe <dll> <case>    one case: loads the DLL as a game does and opens a window
 *
 *  Prints ok/FAILED per check; the exit code is the number of failures.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#include <windows.h>

#include "../src/FullScreenNudge.h"

#include <algorithm>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

static int failures = 0;

static std::string Text( const char *format, ... )
{
    char text[512];
    va_list args;
    va_start( args, format );
    vsnprintf( text, sizeof( text ), format, args );
    va_end( args );
    return text;
}

static void Check( bool passed, const std::string &name )
{
    printf( "%s %s\n", passed ? "ok    " : "FAILED", name.c_str() );
    fflush( stdout );
    if ( !passed ) ++failures;
}

static void CheckTimes()
{
    using enum WindowLook;
    {
        FullScreenWatch w;
        bool early = w.Due( Windowed, 1000 ) || w.Due( FullScreen, 2000 ) || w.Due( FullScreen, 4999 );
        bool first = w.Due( FullScreen, 5000 ) && !w.Nudged( 5000 );
        bool between = w.Due( FullScreen, 11999 );
        Check( !early && first && !between && w.Due( FullScreen, 12000 ) && w.Nudged( 12000 ), "times: due 3 s and 10 s after full screen, then done" );
    }
    {
        FullScreenWatch w;
        bool due = w.Due( Away, 1000 ) || w.Due( FullScreen, 1100 ) || w.Due( FullScreen, 60000 ) || w.Waiting();
        due |= w.Due( Away, 61000 ) || w.Due( FullScreen, 62000 ) || w.Due( FullScreen, 90000 );
        Check( !due, "times: never due when full screen from the start, also after being minimized" );
    }
    for ( WindowLook look : { Windowed, Away } )
    {
        FullScreenWatch w;
        w.Due( Windowed, 1000 );
        w.Due( FullScreen, 2000 );
        bool due = w.Due( look, 4000 ) || w.Waiting() || w.Due( FullScreen, 5000 ) || w.Due( FullScreen, 7999 );
        Check( !due && w.Due( FullScreen, 8000 ) && !w.Nudged( 8000 ) && !w.Due( look, 9000 ) && !w.Due( FullScreen, 10000 ) &&
               w.Due( FullScreen, 13000 ) && !w.Nudged( 13000 ),
               look == Windowed ? "times: starts over after leaving full screen" : "times: starts over after being minimized or hidden" );
    }
    {
        FullScreenWatch w; // toggled after the first nudge, as often as the number says
        const auto nudges = [&]( int toggles )
        {
            w = {};
            ULONGLONG now = 1000;
            for ( int count = 1;; ++count )
            {
                if ( toggles-- >= 0 ) w.Due( Windowed, now += 100 );
                w.Due( FullScreen, now += 100 );
                if ( w.Due( FullScreen, now += 7000 ) && w.Nudged( now ) ) return count;
                if ( count == 50 ) return count;
            }
        };
        Check( nudges( 0 ) == 2 && nudges( 1 ) == 3 && nudges( 2 ) == 4, "times: both nudges still come after toggling full screen twice" );
        Check( nudges( 1000 ) == 4, "times: a game that leaves full screen at every nudge gets no more than 4" );
    }
}

// ---------------------------------------------------------------------------------------------------------------------

enum { ToFullScreen = 1, Act, End };                    // timers
static std::string test;                                // the case
static std::vector<SIZE> sizes;                         // every size the window got once it was full screen
static std::vector<DWORD> times;                        // and when, in milliseconds since then
static std::string history;                             // the same with times, for the output
static DWORD fullSince;
static RECT full;                                       // the window's rectangle in full screen

static bool Is( const char *name ) { return test == name; }
static LONG Width( const RECT &r ) { return r.right - r.left; }
static LONG Height( const RECT &r ) { return r.bottom - r.top; }

static RECT MonitorOf( HWND h )
{
    MONITORINFO m = {};
    m.cbSize = sizeof( m );
    GetMonitorInfoW( MonitorFromWindow( h, MONITOR_DEFAULTTONEAREST ), &m );
    return m.rcMonitor;
}

// As the game this was found with does it: maximized first, then without its border, its client area on the monitor.
static void GoFullScreen( HWND h )
{
    LONG style = GetWindowLongW( h, GWL_STYLE ) & ~( WS_BORDER | WS_THICKFRAME );
    RECT r = MonitorOf( h );
    AdjustWindowRectExForDpi( &r, style, FALSE, 0, GetDpiForWindow( h ) );
    SetWindowLongW( h, GWL_STYLE, style );
    SetWindowPos( h, nullptr, r.left, r.top, Width( r ), Height( r ), SWP_NOZORDER | SWP_FRAMECHANGED );
    GetWindowRect( h, &full );
    fullSince = GetTickCount();
}

static void OwnSize( HWND h ) { SetWindowPos( h, nullptr, 50, 60, 400, 300, SWP_NOZORDER ); }

static LRESULT CALLBACK Proc( HWND h, UINT msg, WPARAM wp, LPARAM lp )
{
    switch ( msg )
    {
    case WM_WINDOWPOSCHANGED:
    {
        const WINDOWPOS &p = *(const WINDOWPOS *)lp;
        if ( !fullSince || ( p.flags & SWP_NOSIZE ) ) break;
        sizes.push_back( { p.cx, p.cy } );
        times.push_back( GetTickCount() - fullSince );
        history += Text( " %dx%d at %.2f s", p.cx, p.cy, times.back() / 1000.0 );
        if ( p.cy == Height( full ) + 1 ) // the nudge
        {
            if ( Is( "resizes" ) || Is( "moves" ) || ( Is( "minimizes" ) && sizes.size() == 1 ) ) PostMessageW( h, WM_APP, 0, 0 );
            if ( Is( "busy-after" ) ) Sleep( 2000 );
            if ( Is( "exit-nudge" ) ) ExitProcess( 7 );
        }
        else if ( Is( "busy-after" ) ) Sleep( 500 );
        break;
    }
    case WM_NULL: // the watcher asks whether this thread answers, just before it sends the nudge
        if ( Is( "busy-between" ) && fullSince && sizes.empty() ) PostMessageW( h, WM_APP + 1, 0, 0 );
        break;
    case WM_APP + 1:
        Sleep( 2000 );
        return 0;
    case WM_APP:
        if ( Is( "resizes" ) )
        {
            Sleep( 1000 ); // so it's busy when the undo is due
            OwnSize( h );
        }
        else if ( Is( "minimizes" ) )
        {
            Sleep( 150 ); // so the watcher, 100 ms on, asks before the window is minimized and gets its answer after
            ShowWindow( h, SW_MINIMIZE );
            SetTimer( h, Act, 1000, nullptr );
        }
        else SetWindowPos( h, nullptr, 50, 60, 0, 0, SWP_NOZORDER | SWP_NOSIZE );
        return 0;
    case WM_TIMER:
        KillTimer( h, wp );
        if ( wp == ToFullScreen ) GoFullScreen( h );
        if ( wp == End ) PostQuitMessage( 0 );
        if ( wp != Act ) return 0;
        if ( Is( "leaves" ) ) OwnSize( h );
        if ( Is( "minimizes" ) ) ShowWindow( h, SW_RESTORE );
        if ( Is( "busy-before" ) ) Sleep( 4000 );
        if ( Is( "exit-wait" ) ) ExitProcess( 7 );
        return 0;
    }
    return DefWindowProcW( h, msg, wp, lp );
}

struct Case
{
    const char *name;
    UINT act, end;  // milliseconds after going full screen
    size_t nudges;  // how many pairs, by then
    int exit;
};

static const Case cases[] = {
    { "pair", 0, 11500, 2, 0 },         // windowed, then full screen
    { "dpi-aware", 0, 5000, 1, 0 },     // the same in a per-monitor aware window; the process isn't
    { "from-start", 0, 5000, 0, 0 },    // full screen from the start
    { "leaves", 2000, 6000, 0, 0 },     // leaves full screen before it's due
    { "resizes", 0, 5000, 0, 0 },       // is busy, then takes a size of its own, between the two changes
    { "moves", 0, 5000, 1, 0 },         // moves in between, keeping the size it has
    { "minimizes", 0, 7000, 1, 0 },     // is minimized in between, for a second
    { "busy-before", 2500, 9000, 1, 0 },// its thread is busy when the nudge is due
    { "busy-between", 0, 9000, 1, 0 },  // it answers, then is busy while the first change waits for it
    { "busy-after", 0, 10000, 1, 0 },   // its thread is busy with the new sizes
    { "exit-wait", 1500, 9000, 0, 7 },  // the program ends while the watcher waits
    { "exit-nudge", 0, 9000, 0, 7 },    // and between the two changes
};

static void RunCase( const Case &c, const char *dll )
{
    const auto name = [&]( const char *what ) { return Text( "%s: %s", c.name, what ); };
    using Query = HRESULT( WINAPI * )( REFCLSID, REFIID, void ** );
    HMODULE module = LoadLibraryA( dll );
    Query query = module ? (Query)GetProcAddress( module, "QueryApiImpl" ) : nullptr;
    void *out = nullptr;
    if ( !query ) return Check( false, name( "the DLL loads" ) );
    query( GUID{}, GUID{}, &out );

    if ( Is( "dpi-aware" ) ) SetThreadDpiAwarenessContext( DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 );
    WNDCLASSW cls = {};
    cls.lpfnWndProc = Proc;
    cls.hInstance = GetModuleHandleW( nullptr );
    cls.hCursor = LoadCursorW( nullptr, (LPCWSTR)IDC_ARROW );
    cls.hbrBackground = (HBRUSH)GetStockObject( BLACK_BRUSH );
    cls.lpszClassName = L"fullscreentest";
    RegisterClassW( &cls );
    const bool start = Is( "from-start" );
    const bool maximized = !Is( "minimizes" ); // a maximized window is given a new size when it's restored, so can't show a wrong one
    HWND h = CreateWindowW( cls.lpszClassName, L"Full-screen nudge test", WS_OVERLAPPEDWINDOW | ( maximized ? WS_MAXIMIZE : 0 ), 40, 40, 800, 600, nullptr, nullptr, cls.hInstance, nullptr );
    if ( start ) GoFullScreen( h );
    ShowWindow( h, start ? SW_SHOWNA : maximized ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL );
    if ( start ) GoFullScreen( h );
    const UINT windowed = start ? 0 : 1000;
    if ( !start ) SetTimer( h, ToFullScreen, windowed, nullptr );
    if ( c.act ) SetTimer( h, Act, windowed + c.act, nullptr );
    SetTimer( h, End, windowed + c.end, nullptr );
    // The watcher must do without the program's hold on the DLL.
    if ( Is( "pair" ) ) FreeLibrary( module );
    for ( MSG msg; GetMessageW( &msg, nullptr, 0, 0 ) > 0; ) DispatchMessageW( &msg );

    RECT now, client, monitor = MonitorOf( h );
    GetWindowRect( h, &now );
    GetClientRect( h, &client );
    printf( "%s: dpi %u, monitor %ldx%ld, full-screen window %ldx%ld; sizes after:%s\n", c.name, GetDpiForWindow( h ), Width( monitor ),
            Height( monitor ), Width( full ), Height( full ), history.empty() ? " none" : history.c_str() );
    if ( c.exit ) return Check( false, name( "the program ended" ) );

    const bool own = Is( "resizes" );
    size_t taller = 0, back = 0, other = 0;
    DWORD shortest = ~0u; // between taller and back
    for ( size_t i = 0; i < sizes.size(); ++i )
    {
        const bool width = sizes[i].cx == Width( full );
        if ( width && sizes[i].cy == Height( full ) + 1 && i % 2 == 0 ) ++taller;
        else if ( width && sizes[i].cy == Height( full ) && i % 2 == 1 )
        {
            ++back;
            shortest = std::min( shortest, times[i] - times[i - 1] );
        }
        else ++other;
    }
    if ( own ) Check( taller == 1 && back == 0 && other == 1, name( "one pixel taller, then its own size" ) );
    else if ( Is( "leaves" ) ) Check( !taller && other == 1, name( "no nudge" ) );
    else if ( Is( "minimizes" ) ) Check( taller, name( "one pixel taller" ) );
    else Check( taller == c.nudges && back == c.nudges && !other, name( c.nudges ? Text( "exactly %zu time(s) one pixel taller and back", c.nudges ).c_str() : "no nudge" ) );

    // The game has to draw at the taller size for the nudge to help; the watcher gives it 100 ms.
    if ( back && !Is( "minimizes" ) ) Check( shortest >= 80, name( Text( "time to draw in between (%lu ms)", shortest ).c_str() ) );

    if ( own || Is( "leaves" ) ) Check( now.left == 50 && now.top == 60 && Width( now ) == 400 && Height( now ) == 300, name( "ends where the program put it" ) );
    else if ( Is( "moves" ) ) Check( now.left == 50 && now.top == 60 && Width( now ) == Width( full ) && Height( now ) == Height( full ), name( "ends where the program moved it, at the full-screen size" ) );
    else Check( EqualRect( &now, &full ) && client.right == Width( monitor ) && client.bottom == Height( monitor ), name( "ends at the full-screen size" ) );
    if ( Is( "pair" ) ) Check( !GetModuleHandleA( dll ), name( "the watcher ended and let go of the DLL" ) );
    DestroyWindow( h );
}

static void RunAll( const char *dll )
{
    std::vector<HANDLE> running;
    char self[MAX_PATH];
    GetModuleFileNameA( nullptr, self, MAX_PATH );
    GetDesktopWindow(); // starts Wine's desktop, once and before the cases, which can hang starting it together
    for ( const Case &c : cases )
    {
        STARTUPINFOA si = {};
        si.cb = sizeof( si );
        PROCESS_INFORMATION pi = {};
        std::string line = Text( "\"%s\" \"%s\" %s", self, dll, c.name );
        if ( CreateProcessA( self, line.data(), nullptr, nullptr, TRUE, 0, nullptr, nullptr, &si, &pi ) ) CloseHandle( pi.hThread );
        running.push_back( pi.hProcess );
        Sleep( 200 );
    }
    const ULONGLONG start = GetTickCount64();
    for ( size_t i = 0; i < running.size(); ++i )
    {
        const ULONGLONG spent = GetTickCount64() - start;
        DWORD code = ~0u;
        if ( !running[i] || WaitForSingleObject( running[i], spent < 30000 ? (DWORD)( 30000 - spent ) : 0 ) )
        {
            if ( running[i] ) TerminateProcess( running[i], 1 );
            Check( false, Text( "%s: ends by itself", cases[i].name ) );
            continue;
        }
        GetExitCodeProcess( running[i], &code );
        if ( cases[i].exit || code ) Check( code == (DWORD)cases[i].exit, Text( "%s: exit code %lu, expected %d", cases[i].name, code, cases[i].exit ) );
    }
}

int main( int argc, char **argv )
{
    if ( argc < 3 )
    {
        CheckTimes();
        if ( argc == 2 ) RunAll( argv[1] );
        return failures;
    }
    test = argv[2];
    for ( const Case &c : cases )
        if ( Is( c.name ) )
        {
            RunCase( c, argv[1] );
            return failures;
        }
    printf( "no case %s\n", argv[2] );
    return 99;
}
