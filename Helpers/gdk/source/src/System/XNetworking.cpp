/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XNetworking
 *
 * Written by Weather
 *  (ported from WineGDK dlls/xgameruntime/GDKComponent/System/XNetworking.cpp)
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

#include <atomic>
#include <new>

struct ConnectivityHintNotification
{
    XNetworkingConnectivityHintChangedCallback *callback;
    void *context;
};

static std::atomic<UINT64> s_networkingToken{ 1 };

static void GetConnectivityHint( XNetworkingConnectivityHint *hint )
{
    hint->ianaInterfaceType = 6; // There's no direct way to get NDIS interface type in userspace; report Ethernet.
    hint->roaming = FALSE;
    hint->overDataLimit = FALSE;
    hint->networkInitialized = TRUE;
    hint->approachingDataLimit = FALSE;
    hint->connectivityLevel = XNetworkingConnectivityLevelHint::InternetAccess;
    hint->connectivityCost = XNetworkingConnectivityCostHint::Unrestricted;
}

static void WINAPI NotifyConnectivityHint( void *context, BOOLEAN canceled )
{
    auto *notification = static_cast<ConnectivityHintNotification *>( context );
    XNetworkingConnectivityHint hint;

    if ( !canceled )
    {
        GetConnectivityHint( &hint );
        notification->callback( notification->context, &hint );
    }
    delete notification;
}

class XNetworkingImpl :
    public IXNetworkingImpl2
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
             iid == __uuidof( IXNetworkingImpl ) ||
             iid == __uuidof( IXNetworkingImpl2 ) )
        {
            AddRef();
            *out = static_cast<IXNetworkingImpl2 *>(this);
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

    HRESULT WINAPI XNetworkingQueryPreferredLocalUdpMultiplayerPort( UINT16 *preferredLocalUdpMultiplayerPort ) override
    {
        FIXME( "preferredLocalUdpMultiplayerPort %p stub!\n", preferredLocalUdpMultiplayerPort );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQueryPreferredLocalUdpMultiplayerPortAsync( XAsyncBlock *asyncBlock ) override
    {
        FIXME( "asyncBlock %p stub!\n", asyncBlock );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQueryPreferredLocalUdpMultiplayerPortAsyncResult( XAsyncBlock *asyncBlock, UINT16 *preferredLocalUdpMultiplayerPort ) override
    {
        FIXME( "asyncBlock %p, preferredLocalUdpMultiplayerPort %p stub!\n", asyncBlock, preferredLocalUdpMultiplayerPort );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingRegisterPreferredLocalUdpMultiplayerPortChanged( XTaskQueueHandle queue, PVOID context, XNetworkingPreferredLocalUdpMultiplayerPortChangedCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        FIXME( "queue %p, context %p, callback %p, token %p stub!\n", queue, context, callback, token );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XNetworkingUnregisterPreferredLocalUdpMultiplayerPortChanged( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        FIXME( "token %llu, wait %d stub!\n", token.token, wait );
        return FALSE;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlAsync( LPCSTR url, XAsyncBlock *asyncBlock ) override
    {
        FIXME( "url %s, asyncBlock %p stub!\n", url, asyncBlock );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlAsyncResultSize( XAsyncBlock *asyncBlock, SIZE_T *securityInformationBufferByteCount ) override
    {
        FIXME( "asyncBlock %p, securityInformationBufferByteCount %p stub!\n", asyncBlock, securityInformationBufferByteCount );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlAsyncResult( XAsyncBlock *asyncBlock, SIZE_T securityInformationBufferByteCount, SIZE_T *securityInformationBufferByteCountUsed, UINT8 *securityInformationBuffer, XNetworkingSecurityInformation **securityInformation ) override
    {
        FIXME( "asyncBlock %p, securityInformationBufferByteCount %llu, securityInformationBufferByteCountUsed %p, securityInformationBuffer %p, securityInformation %p stub!\n", asyncBlock, (unsigned long long)securityInformationBufferByteCount, securityInformationBufferByteCountUsed, securityInformationBuffer, securityInformation );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlUtf16Async( LPCWSTR url, XAsyncBlock *asyncBlock ) override
    {
        FIXME( "url %p, asyncBlock %p stub!\n", url, asyncBlock );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlUtf16AsyncResultSize( XAsyncBlock *asyncBlock, SIZE_T *securityInformationBufferByteCount ) override
    {
        FIXME( "asyncBlock %p, securityInformationBufferByteCount %p stub!\n", asyncBlock, securityInformationBufferByteCount );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQuerySecurityInformationForUrlUtf16AsyncResult( XAsyncBlock *asyncBlock, SIZE_T securityInformationBufferByteCount, SIZE_T *securityInformationBufferByteCountUsed, UINT8 *securityInformationBuffer, XNetworkingSecurityInformation **securityInformation ) override
    {
        FIXME( "asyncBlock %p, securityInformationBufferByteCount %llu, securityInformationBufferByteCountUsed %p, securityInformationBuffer %p, securityInformation %p stub!\n", asyncBlock, (unsigned long long)securityInformationBufferByteCount, securityInformationBufferByteCountUsed, securityInformationBuffer, securityInformation );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingVerifyServerCertificate( PVOID requestHandle, const XNetworkingSecurityInformation *securityInformation ) override
    {
        FIXME( "requestHandle %p, securityInformation %p stub!\n", requestHandle, securityInformation );
        return S_OK;
    }

    HRESULT WINAPI XNetworkingGetConnectivityHint( XNetworkingConnectivityHint *connectivityHint ) override
    {
        TRACE( "connectivityHint %p\n", connectivityHint );

        if ( !connectivityHint ) return E_POINTER;
        GetConnectivityHint( connectivityHint );
        return S_OK;
    }

    HRESULT WINAPI XNetworkingRegisterConnectivityHintChanged( XTaskQueueHandle queue, PVOID context, XNetworkingConnectivityHintChangedCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        XTaskQueueHandle processQueue = nullptr;
        HRESULT hr = E_FAIL;

        FIXME( "queue %p, context %p, callback %p, token %p semi-stub!\n", queue, context, callback, token );

        if ( !callback || !token ) return E_INVALIDARG;
        token->token = s_networkingToken++;

        // The hint never changes, so it is delivered once, on the caller's queue (WineGDK called it inline).
        auto *notification = new (std::nothrow) ConnectivityHintNotification{ callback, context };
        if ( !notification ) return E_OUTOFMEMORY;

        if ( !queue && XTaskQueueGetCurrentProcessTaskQueue( &processQueue ) )
            queue = processQueue;
        if ( queue )
            hr = XTaskQueueSubmitCallback( queue, XTaskQueuePort::Completion, notification, NotifyConnectivityHint );
        if ( processQueue )
            XTaskQueueCloseHandle( processQueue );
        if ( FAILED( hr ) )
            NotifyConnectivityHint( notification, FALSE );

        return S_OK;
    }

    BOOLEAN WINAPI XNetworkingUnregisterConnectivityHintChanged( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        TRACE( "token %llu, wait %d\n", token.token, wait );
        return TRUE;
    }

    HRESULT WINAPI XNetworkingQueryConfigurationSetting( XNetworkingConfigurationSetting configurationSetting, UINT64 *value ) override
    {
        FIXME( "configurationSetting %d, value %p stub!\n", (int)configurationSetting, value );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingSetConfigurationSetting( XNetworkingConfigurationSetting configurationParameter, UINT64 value ) override
    {
        FIXME( "configurationParameter %d, value %llu stub!\n", (int)configurationParameter, value );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XNetworkingQueryStatistics( XNetworkingStatisticsType statisticsType, XNetworkingStatisticsBuffer *statisticsBuffer ) override
    {
        FIXME( "statisticsType %d, statisticsBuffer %p stub!\n", (int)statisticsType, statisticsBuffer );
        return E_NOTIMPL;
    }

private:
    std::atomic_long ref{ 1 };
};

static XNetworkingImpl g_x_networking;

IXNetworkingImpl2 *x_networking = static_cast<IXNetworkingImpl2*>(&g_x_networking);
