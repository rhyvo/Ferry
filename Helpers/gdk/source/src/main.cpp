/*
 * Xbox Game runtime Library
 *
 * Written by Weather.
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

#include <initguid.h>
#include <mutex>
#include <set>
#include <string>
#include "private.h"
#include "FullScreenNudge.h"

#ifdef __cplusplus
extern "C" {
#endif

static volatile LONG loggerInitialized = FALSE;

BOOL WINAPI DllMain( HINSTANCE hinst, DWORD reason, void *reserved )
{
    if ( !loggerInitialized )
    {
        InitializeLogging();
        loggerInitialized = TRUE;
    }

    TRACE("inst %p, reason %lu, reserved %p.\n", hinst, reason, reserved);

    switch (reason)
    {
        case DLL_PROCESS_ATTACH:
        {
            DisableThreadLibraryCalls(hinst);
            break;
        }
        case DLL_PROCESS_DETACH:
        {
            if (reserved) break;
            break;
        }
    }

    return TRUE;
}

HRESULT WINAPI InitializeApiImplEx2( ULONG gdkVer, ULONG gsVer, char mode, const INITIALIZE_OPTIONS *options )
{
    TRACE( "gdkVer %ld, gsVer %ld, mode %d, options %p.\n", gdkVer, gsVer, mode, options );
    return S_OK;
}

HRESULT WINAPI InitializeApiImplEx( ULONG gdkVer, ULONG gsVer, char mode )
{
    return InitializeApiImplEx2( gdkVer, gsVer, mode, NULL );
}

HRESULT WINAPI InitializeApiImpl( ULONG gdkVer, ULONG gsVer )
{
    return InitializeApiImplEx2( gdkVer, gsVer, 0, NULL );
}

HRESULT WINAPI QueryApiImpl( REFCLSID clsid, REFIID iid, void **out )
{
    // ------------ FOR FUTURE REFERENCES ------------
    //
    // Interfaces returned are COM interfaces and inherit IUnknown*
    //
    //  On MSDN, There's no official documentation on the order of these interfaces and functions.
    // However, we can hook a dummy `xgameruntime.dll` into test environments and individually query
    // each class and what signatures they posses. Once we've pass through an empty IUnknown* interface,
    // we can reconstruct the vtable of each class based on what function gets called.
    //
    //  Example: (e349bd1a-fc20-4e40-b99c-4178cc6b409f) corresponds to part of the `ISystem` class and implements
    // these functions in order:
    //
    //  /*** IUnknown methods ***/
    //  IXSystemImpl_QueryInterface,                    (offset 0)
    //  IXSystemImpl_AddRef,                            (offset 8)
    //  IXSystemImpl_Release,                           (offset 16)
    //  /*** IXSystemImpl methods ***/
    //  IXSystemImpl_XSystemGetConsoleId                (offset 24)
    //  IXSystemImpl_XSystemGetXboxLiveSandboxId        (offset 32)
    //  IXSystemImpl_XSystemGetAppSpecificDeviceId      (offset 40)
    //  IXSystemImpl_XSystemHandleTrack                 (offset 48)
    //  IXSystemImpl_XSystemIsHandleValid               (offset 56)
    //  IXSystemImpl_XSystemAllowFullDownloadBandwidth  (offset 64)
    //
    HRESULT hr = REGDB_E_CLASSNOTREG;
    LPCSTR name = nullptr;
    CHAR clsidStr[39], iidStr[39], line[256];

    StartFullScreenNudge(); // here: every game asks for its services as it starts

    if ( IsEqualGUID( clsid, CLSID_XThreadingImpl ) )
    {
        name = "XThreadingImpl";
        hr = x_threading_impl->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XSystemImpl ) )
    {
        name = "XSystemImpl";
        hr = x_system->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XSystemAnalyticsImpl ) )
    {
        name = "XSystemAnalyticsImpl";
        hr = x_system_analytics->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XGameRuntimeFeatureImpl ) )
    {
        name = "XGameRuntimeFeatureImpl";
        hr = x_game_runtime_feature->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XNetworkingImpl ) )
    {
        name = "XNetworkingImpl";
        hr = x_networking->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XUserImpl ) )
    {
        name = "XUserImpl";
        hr = x_user->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XUserDeviceImpl ) )
    {
        name = "XUserDeviceImpl (offline)";
        hr = x_user_device->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XStoreImpl ) )
    {
        name = "XStoreImpl (store unavailable)";
        hr = x_store->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XGameImpl ) )
    {
        name = "XGameImpl";
        hr = x_game->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XPackageImpl ) )
    {
        name = "XPackageImpl (not available)";
        hr = x_package->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XGameActivationImpl ) )
    {
        name = "XGameActivationImpl (not available)";
        hr = x_game_activation->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XAccessibilityImpl ) )
    {
        name = "XAccessibilityImpl (not available)";
        hr = x_accessibility->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XErrorImpl ) )
    {
        name = "XErrorImpl (not available)";
        hr = x_error->QueryInterface( iid, out );
    }
    else if ( IsEqualGUID( clsid, CLSID_XGameEventImpl ) )
    {
        name = "XGameEventImpl (not available)";
        hr = x_game_event->QueryInterface( iid, out );
    }
    else if ( out )
    {
        *out = nullptr;
    }

    // Each kind of request is logged once, served or not, so the services a game needs can be listed from its log.
    // Games ask hundreds of times a second; logging every call fills the log (and the disk) in a long session.
    // debugstr_guid() reuses one buffer, so each GUID is copied out before the next call.
    lstrcpynA( clsidStr, debugstr_guid( &clsid ), sizeof( clsidStr ) );
    lstrcpynA( iidStr, debugstr_guid( &iid ), sizeof( iidStr ) );
    snprintf( line, sizeof( line ), "xgameruntime: QueryApiImpl clsid %s (%s) iid %s -> %#lx\n",
              clsidStr, name ? name : "not implemented", iidStr, hr );
    {
        static std::mutex seenLock;
        static std::set<std::string> seen;
        std::lock_guard<std::mutex> guard( seenLock );
        if ( !seen.insert( line ).second )
            return hr;
    }
    OutputDebugStringA( line );
    // The logger already prints the function name, so skip the "xgameruntime: QueryApiImpl " prefix.
    if ( name && SUCCEEDED( hr ) )
        INFO( "%s", line + 27 );
    else
        FIXME( "%s", line + 27 );

    return hr;
}

HRESULT WINAPI UninitializeApiImpl()
{
    TRACE("stub!\n");
    return E_NOTIMPL;
}

HRESULT WINAPI XErrorReport( HRESULT status, LPCSTR message )
{
    TRACE("stub!\n");
    return E_NOTIMPL;
}

#ifdef __cplusplus
}
#endif