/*
 * Xbox Game runtime Library
 *  Full-screen nudge: a game that goes full screen while it starts can keep drawing at its old, smaller size. The
 *  picture is stretched over the screen and clicks land beside the pointer, until the window's size changes once more.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 */

#ifndef __XGAMERUNTIME_FULL_SCREEN_NUDGE_H__
#define __XGAMERUNTIME_FULL_SCREEN_NUDGE_H__

#include <windows.h>

// Starts the watcher, once per process; later calls do nothing.
void StartFullScreenNudge();

enum class WindowLook
{
    Away,       // hidden, minimized or too small to be the game's: says nothing about how it starts
    Windowed,
    FullScreen, // its client area is exactly its monitor
};

// When one window is due a nudge. Makes no Windows calls, so the tests drive it with made-up times (milliseconds).
class FullScreenWatch
{
public:
    bool Due( WindowLook look, ULONGLONG now )
    {
        if ( look == WindowLook::Windowed ) wasWindowed = true;
        if ( look != WindowLook::FullScreen || !wasWindowed )
        {
            due = 0;
            nudges = 0;
            return false;
        }
        if ( !due ) due = now + 3000; // the game is still loading when it goes full screen
        return now >= due;
    }

    // True when that was the last one. The second is for slower Macs, whose game isn't ready for the first.
    bool Nudged( ULONGLONG now )
    {
        due = now + 7000;
        // 4 in all: enough for a player who toggles full screen twice while the game loads, and an end for a game that
        // answers every size change by leaving full screen for a moment, which would start over each time.
        ++total;
        return ++nudges == 2 || total == 4;
    }

    bool Waiting() const { return due != 0; }

private:
    bool wasWindowed = false;
    ULONGLONG due = 0;
    int nudges = 0; // since it last went full screen
    int total = 0;
};

#endif
