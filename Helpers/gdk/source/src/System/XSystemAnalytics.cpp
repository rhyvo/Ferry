/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XSystemAnalytics
 *
 * Written by Weather
 *  (ported from WineGDK dlls/xgameruntime/GDKComponent/System/XSystemAnalytics.cpp)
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
#include <cstdlib>
#include <atomic>

using namespace ABI::Windows::System::Profile;

// combase is resolved at run time so this DLL keeps no import on it.
typedef HRESULT (WINAPI *RoGetActivationFactory_t)( HSTRING, REFIID, void ** );
typedef HRESULT (WINAPI *WindowsCreateString_t)( LPCWSTR, UINT32, HSTRING * );
typedef HRESULT (WINAPI *WindowsDeleteString_t)( HSTRING );
typedef LPCWSTR (WINAPI *WindowsGetStringRawBuffer_t)( HSTRING, UINT32 * );
typedef LONG (WINAPI *RtlGetVersion_t)( OSVERSIONINFOW * );

// Reads Windows.System.Profile.AnalyticsInfo.VersionInfo, like WineGDK does.
static BOOL QueryAnalyticsInfo( XSystemAnalyticsInfo *info )
{
    HMODULE combase = LoadLibraryA( "combase.dll" );
    if ( !combase ) return FALSE;

    auto pRoGetActivationFactory = (RoGetActivationFactory_t)(void *)GetProcAddress( combase, "RoGetActivationFactory" );
    auto pWindowsCreateString = (WindowsCreateString_t)(void *)GetProcAddress( combase, "WindowsCreateString" );
    auto pWindowsDeleteString = (WindowsDeleteString_t)(void *)GetProcAddress( combase, "WindowsDeleteString" );
    auto pWindowsGetStringRawBuffer = (WindowsGetStringRawBuffer_t)(void *)GetProcAddress( combase, "WindowsGetStringRawBuffer" );
    if ( !pRoGetActivationFactory || !pWindowsCreateString || !pWindowsDeleteString || !pWindowsGetStringRawBuffer )
        return FALSE;

    LPCWSTR analytics_info_str = RuntimeClass_Windows_System_Profile_AnalyticsInfo;
    HSTRING analytics_info_class = nullptr, deviceFamily = nullptr, deviceFamilyVersion = nullptr;
    IAnalyticsInfoStatics *analytics_info_statics = nullptr;
    IAnalyticsVersionInfo *analytics_version_info = nullptr;
    CHAR str[128];
    BOOL ok = FALSE;

    if ( FAILED( pWindowsCreateString( analytics_info_str, lstrlenW( analytics_info_str ), &analytics_info_class ) ) )
        return FALSE;

    HRESULT status = pRoGetActivationFactory( analytics_info_class, __uuidof( IAnalyticsInfoStatics ), (void **)&analytics_info_statics );
    pWindowsDeleteString( analytics_info_class );
    if ( FAILED( status ) ) return FALSE;

    status = analytics_info_statics->get_VersionInfo( &analytics_version_info );
    analytics_info_statics->Release();
    if ( FAILED( status ) ) return FALSE;

    if ( SUCCEEDED( analytics_version_info->get_DeviceFamily( &deviceFamily ) ) &&
         SUCCEEDED( analytics_version_info->get_DeviceFamilyVersion( &deviceFamilyVersion ) ) )
    {
        // DeviceFamily is "Windows.Desktop": family "Windows", form "Desktop".
        if ( WideCharToMultiByte( CP_UTF8, 0, pWindowsGetStringRawBuffer( deviceFamily, nullptr ), -1, str, sizeof( str ), nullptr, nullptr ) )
        {
            PSTR splitter = strchr( str, '.' );
            if ( splitter )
            {
                *splitter = '\0';
                lstrcpynA( info->family, str, sizeof( info->family ) );
                lstrcpynA( info->form, splitter + 1, sizeof( info->form ) );
            }
        }

        // DeviceFamilyVersion is a decimal string of the packed 64-bit version.
        if ( WideCharToMultiByte( CP_UTF8, 0, pWindowsGetStringRawBuffer( deviceFamilyVersion, nullptr ), -1, str, sizeof( str ), nullptr, nullptr ) )
        {
            ULONGLONG version = strtoull( str, nullptr, 10 );
            info->osVersion.major = (UINT16)(version >> 48);
            info->osVersion.minor = (UINT16)((version >> 32) & 0xFFFF);
            info->osVersion.build = (UINT16)((version >> 16) & 0xFFFF);
            info->osVersion.revision = (UINT16)(version & 0xFFFF);
            ok = info->osVersion.major != 0 && info->family[0];
        }
    }

    if ( deviceFamily ) pWindowsDeleteString( deviceFamily );
    if ( deviceFamilyVersion ) pWindowsDeleteString( deviceFamilyVersion );
    analytics_version_info->Release();
    return ok;
}

class XSystemAnalyticsImpl :
    public IXSystemAnalyticsImpl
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
             iid == __uuidof( IXSystemAnalyticsImpl ) )
        {
            AddRef();
            *out = static_cast<IXSystemAnalyticsImpl *>(this);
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

    XSystemAnalyticsInfo* WINAPI XSystemGetAnalyticsInfo( XSystemAnalyticsInfo* __ret ) override
    {
        XSystemAnalyticsInfo info{};

        TRACE( "iface %p.\n", this );

        // WineGDK returns nullptr when WinRT fails, which leaves the caller's struct uninitialised.
        // Here we fall back to "Windows"/"Desktop" and the version ntdll reports.
        if ( !QueryAnalyticsInfo( &info ) )
        {
            OSVERSIONINFOW os{};
            os.dwOSVersionInfoSize = sizeof( os );
            auto pRtlGetVersion = (RtlGetVersion_t)(void *)GetProcAddress( GetModuleHandleA( "ntdll.dll" ), "RtlGetVersion" );

            WARN( "AnalyticsInfo unavailable, using RtlGetVersion.\n" );
            info = XSystemAnalyticsInfo{};
            lstrcpynA( info.family, "Windows", sizeof( info.family ) );
            lstrcpynA( info.form, "Desktop", sizeof( info.form ) );
            if ( pRtlGetVersion && !pRtlGetVersion( &os ) )
            {
                info.osVersion.major = (UINT16)os.dwMajorVersion;
                info.osVersion.minor = (UINT16)os.dwMinorVersion;
                info.osVersion.build = (UINT16)os.dwBuildNumber;
            }
        }

        info.hostingOsVersion = info.osVersion;

        TRACE( "family %s, form %s, os %u.%u.%u.%u\n", info.family, info.form, info.osVersion.major, info.osVersion.minor, info.osVersion.build, info.osVersion.revision );

        *__ret = info;
        return __ret;
    }

private:
    std::atomic_long ref{ 1 };
};

static XSystemAnalyticsImpl g_x_system_analytics;

IXSystemAnalyticsImpl *x_system_analytics = static_cast<IXSystemAnalyticsImpl*>(&g_x_system_analytics);
