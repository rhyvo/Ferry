/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XSystem
 *
 * Written by Weather
 *  (ported from WineGDK dlls/xgameruntime/GDKComponent/System/XSystem.cpp)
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

#include <cstring>
#include <atomic>

const INT32 XSystemConsoleIdBytes = 39;
const INT32 XSystemXboxLiveSandboxIdMaxBytes = 16;
const INT32 XSystemAppSpecificDeviceIdBytes = 45;

// Builds a stable 44 character id (base64 of 32 bytes) from the machine GUID and the executable name,
// so it stays the same for one game in one prefix and differs between games, like on Windows.
static void BuildAppSpecificDeviceId( LPSTR id )
{
    static const char base64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    CHAR seed[MAX_PATH + 64] = {};
    CHAR exe[MAX_PATH] = {};
    DWORD size = sizeof( seed ) - MAX_PATH;
    UINT8 bytes[33] = {};
    HKEY key;

    if ( !RegOpenKeyExA( HKEY_LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Cryptography", 0, KEY_READ | KEY_WOW64_64KEY, &key ) )
    {
        if ( RegQueryValueExA( key, "MachineGuid", nullptr, nullptr, (LPBYTE)seed, &size ) ) seed[0] = '\0';
        RegCloseKey( key );
    }
    if ( !seed[0] )
    {
        size = sizeof( seed ) - MAX_PATH;
        GetComputerNameA( seed, &size );
    }
    GetModuleFileNameA( nullptr, exe, sizeof( exe ) );
    lstrcatA( seed, strrchr( exe, '\\' ) ? strrchr( exe, '\\' ) : exe );

    // Four FNV-1a passes with different offsets give 32 bytes. This is an identifier, not a secret.
    for ( UINT32 pass = 0; pass < 4; pass++ )
    {
        UINT64 hash = 0xcbf29ce484222325ULL ^ ( pass * 0x9e3779b97f4a7c15ULL );
        for ( LPCSTR c = seed; *c; c++ )
            hash = ( hash ^ (UINT8)*c ) * 0x100000001b3ULL;
        memcpy( bytes + pass * 8, &hash, 8 );
    }

    for ( UINT32 i = 0, o = 0; i < 32; i += 3 )
    {
        UINT32 chunk = ( bytes[i] << 16 ) | ( ( i + 1 < 32 ? bytes[i + 1] : 0 ) << 8 ) | ( i + 2 < 32 ? bytes[i + 2] : 0 );
        id[o++] = base64[( chunk >> 18 ) & 63];
        id[o++] = base64[( chunk >> 12 ) & 63];
        id[o++] = i + 1 < 32 ? base64[( chunk >> 6 ) & 63] : '=';
        id[o++] = i + 2 < 32 ? base64[chunk & 63] : '=';
    }
    id[44] = '\0';
}

class XSystemImpl :
    public IXSystemImpl5
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if (!out) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IInspectable ) ||
             iid == __uuidof( IAgileObject ) ||
             iid == __uuidof( IXSystemImpl ) ||
             iid == __uuidof( IXSystemImpl2 ) ||
             iid == __uuidof( IXSystemImpl3 ) ||
             iid == __uuidof( IXSystemImpl4 ) ||
             iid == __uuidof( IXSystemImpl5 ) )
        {
            AddRef();
            *out = static_cast<IXSystemImpl5 *>(this);
            return S_OK;
        }

        FIXME( "%s not implemented, returning E_NOINTERFACE.\n", debugstr_guid( &iid ) );
        *out = nullptr;
        return E_NOINTERFACE;
    }

    ULONG WINAPI
    AddRef() noexcept override
    {
        ULONG curr = static_cast<ULONG>(++ref);
        TRACE( "iface %p increasing refcount to %lu.\n", this, curr );
        return curr;
    }

    ULONG WINAPI
    Release() noexcept override
    {
        ULONG curr = static_cast<ULONG>(--ref);
        TRACE( "iface %p decreasing refcount to %lu.\n", this, curr );

        // Polymorphic classes should not be deleted.
        return curr;
    }

    HRESULT WINAPI XSystemGetConsoleId( INT32 consoleIdSize, LPSTR consoleId, SIZE_T *consoleIdUsed ) override
    {
        // For Windows, Console ID is always `00000000.00000000.00000000.00000000.00`
        LPCSTR Id = "00000000.00000000.00000000.00000000.00";

        TRACE( "consoleIdSize %d, consoleId %p, consoleIdUsed %p\n", consoleIdSize, consoleId, consoleIdUsed );

        if ( consoleIdSize < XSystemConsoleIdBytes )
            return HRESULT_FROM_WIN32( ERROR_INSUFFICIENT_BUFFER );

        if ( consoleIdUsed )
            *consoleIdUsed = std::strlen( Id ) + 1;
        if ( consoleId )
            lstrcpynA( consoleId, Id, consoleIdSize );

        return S_OK;
    }

    HRESULT WINAPI XSystemGetXboxLiveSandboxId( INT32 sandboxIdSize, LPSTR sandboxId, SIZE_T *sandboxIdUsed ) override
    {
        // Always assume RETAIL environment for Wine
        LPCSTR Id = "RETAIL";

        TRACE( "sandboxIdSize %d, sandboxId %p, sandboxIdUsed %p\n", sandboxIdSize, sandboxId, sandboxIdUsed );

        if ( sandboxIdSize < XSystemXboxLiveSandboxIdMaxBytes )
            return HRESULT_FROM_WIN32( ERROR_INSUFFICIENT_BUFFER );

        if ( sandboxIdUsed )
            *sandboxIdUsed = std::strlen( Id ) + 1;
        if ( sandboxId )
            lstrcpynA( sandboxId, Id, sandboxIdSize );

        return S_OK;
    }

    HRESULT WINAPI XSystemGetAppSpecificDeviceId( INT32 appSpecificDeviceIdSize, LPSTR appSpecificDeviceId, SIZE_T *appSpecificDeviceIdUsed ) override
    {
        CHAR Id[XSystemAppSpecificDeviceIdBytes];

        TRACE( "appSpecificDeviceIdSize %d, appSpecificDeviceId %p, appSpecificDeviceIdUsed %p\n", appSpecificDeviceIdSize, appSpecificDeviceId, appSpecificDeviceIdUsed );

        if ( appSpecificDeviceIdSize < XSystemAppSpecificDeviceIdBytes )
            return HRESULT_FROM_WIN32( ERROR_INSUFFICIENT_BUFFER );

        BuildAppSpecificDeviceId( Id );

        if ( appSpecificDeviceIdUsed )
            *appSpecificDeviceIdUsed = std::strlen( Id ) + 1;
        if ( appSpecificDeviceId )
            lstrcpynA( appSpecificDeviceId, Id, appSpecificDeviceIdSize );

        return S_OK;
    }

    HRESULT WINAPI XSystemHandleTrack( XSystemHandleCallback callback, void *context ) override
    {
        // Handle tracking is a debugging aid; nothing is tracked here, the callback is never invoked.
        FIXME( "callback %p, context %p semi-stub!\n", callback, context );
        return S_OK;
    }

    BOOLEAN WINAPI XSystemIsHandleValid( XSystemHandle handle ) override
    {
        FIXME( "handle %p semi-stub!\n", handle );
        return handle != nullptr;
    }

    void WINAPI XSystemAllowFullDownloadBandwidth( BOOLEAN enable ) override
    {
        TRACE( "enable %d\n", enable );
    }

private:
    std::atomic_long ref{ 1 };
};

static XSystemImpl g_x_system;

IXSystemImpl5 *x_system = static_cast<IXSystemImpl5*>(&g_x_system);
