/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XGame
 *
 * Interface and return values from BedrockOnLinux (MIT, Wyze3306/BedrockOnLinux) third_party/winegdk-native5
 * patch 0001 (WineGDK dlls/xgameruntime/GDKComponent/System/XGame.c, LGPL-2.1-or-later). Ported by Rhyvo, MIT/LGPL-2.1.
 * The title id comes from the shared MicrosoftGame.config parser (Auth/GameConfig).
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 * Portions derived from WineGDK (LGPL-2.1-or-later), written by Weather; see LICENSES/LGPL-2.1.txt.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this library; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1301, USA
 */

#include "../private.h"
#include "../Auth/GameConfig.h"

#include <atomic>

// MicrosoftGame.config writes TitleId as exactly eight hex digits; 35760C07 read as decimal would be 35760.
static bool ParseTitleId( const std::wstring &text, UINT32 &titleId )
{
    UINT32 value = 0;
    if ( text.size() != 8 ) return false;
    for ( wchar_t c : text )
    {
        UINT32 digit;
        if ( c >= L'0' && c <= L'9' ) digit = c - L'0';
        else if ( c >= L'a' && c <= L'f' ) digit = c - L'a' + 10;
        else if ( c >= L'A' && c <= L'F' ) digit = c - L'A' + 10;
        else return false;
        value = ( value << 4 ) | digit;
    }
    if ( !value ) return false;
    titleId = value;
    return true;
}

class XGameImpl :
    public IXGameImpl3
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if ( !out ) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IXGameImpl ) ||
             iid == __uuidof( IXGameImpl2 ) ||
             iid == __uuidof( IXGameImpl3 ) )
        {
            AddRef();
            *out = static_cast<IXGameImpl3 *>( this );
            return S_OK;
        }

        FIXME( "%s not implemented, returning E_NOINTERFACE.\n", debugstr_guid( &iid ) );
        return E_NOINTERFACE;
    }

    ULONG WINAPI AddRef() noexcept override
    {
        return static_cast<ULONG>( ++ref );
    }

    ULONG WINAPI Release() noexcept override
    {
        // Polymorphic classes should not be deleted.
        return static_cast<ULONG>( --ref );
    }

    HRESULT WINAPI XGameGetXboxTitleId( UINT32 *titleId ) override
    {
        TRACE( "iface %p, titleId %p\n", this, titleId );

        if ( !titleId ) return E_POINTER;
        *titleId = 0;

        UINT32 value;
        if ( !ParseTitleId( LoadGameConfigBesideExe().titleId, value ) )
            return HRESULT_FROM_WIN32( ERROR_NOT_FOUND );

        *titleId = value;
        return S_OK;
    }

    void WINAPI XLaunchNewGame( const char *exePath, const char *args, XUserHandle defaultUser ) override
    {
        FIXME( "exePath %p, args %p, defaultUser %p stub!\n", exePath, args, defaultUser );
    }

    HRESULT WINAPI XLaunchRestartOnCrash( const char *args, UINT32 reserved ) override
    {
        FIXME( "args %p, reserved %u stub!\n", args, reserved );
        return E_NOTIMPL;
    }

private:
    std::atomic_long ref{ 1 };
};

static XGameImpl g_x_game;

IXGameImpl3 *x_game = static_cast<IXGameImpl3 *>( &g_x_game );
