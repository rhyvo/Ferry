/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XStore
 *
 * Vtable from BedrockOnLinux (MIT, Wyze3306/BedrockOnLinux) third_party/winegdk-native5 patches 0001/0006
 * (WineGDK dlls/xgameruntime/GDKComponent/System/XStore.c, LGPL-2.1-or-later). Ported by Rhyvo, MIT/LGPL-2.1.
 *
 * No Microsoft Store service backs this composite. It exists so a title finds an XStore object at all; the game
 * license and associated-products queries complete asynchronously (XAsyncBegin, Schedule, Complete) with
 * E_GAMESTORE_NETWORK_ERROR, and the Result getters return it too. Patch 0006 failed them in the call itself, but
 * then the title never gets a completion callback and hangs at loading. (A fake success made a signed-in Minecraft
 * walk null containers: patch 0006.)
 * Every other method is E_NOTIMPL (FALSE / nothing for BOOLEAN / void ones).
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

#include <atomic>

static char s_context;

// The store is unavailable, but the title waits for its completion callback: finish the operation asynchronously
// with the network error (XAsyncBegin, Schedule, Complete). Failing the call synchronously leaves a signed-in
// Minecraft stuck on the loading screen. The queues are this DLL's own (it serves XThreadingImpl).
static HRESULT CALLBACK StoreUnavailableProvider( XAsyncOp op, const XAsyncProviderData *data )
{
    switch ( op )
    {
    case XAsyncOp::Begin:
        return XAsyncSchedule( data->async, 0 );
    case XAsyncOp::DoWork:
        XAsyncComplete( data->async, E_GAMESTORE_NETWORK_ERROR, 0 );
        return S_OK;
    default:
        return S_OK;
    }
}

static HRESULT FailAsync( XAsyncBlock *async, const void *identity, const char *name )
{
    WARN( "no store service available, failing %s\n", name );
    return XAsyncBegin( async, nullptr, identity, name, StoreUnavailableProvider );
}

class XStoreImpl :
    public IXStoreImpl6
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if ( !out ) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IXStoreImpl ) ||
             iid == __uuidof( IXStoreImpl2 ) ||
             iid == __uuidof( IXStoreImpl3 ) ||
             iid == __uuidof( IXStoreImpl4 ) ||
             iid == __uuidof( IXStoreImpl5 ) ||
             iid == __uuidof( IXStoreImpl6 ) )
        {
            AddRef();
            *out = static_cast<IXStoreImpl6 *>( this );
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

    HRESULT WINAPI XStoreCreateContext( const XUserHandle user, XStoreContextHandle *storeContextHandle ) override
    {
        TRACE( "iface %p, user %p, storeContextHandle %p\n", this, user, storeContextHandle );
        if ( !storeContextHandle ) return E_INVALIDARG;
        // Nothing real stands behind a context; hand out a stable non-null handle so callers carry on to the queries.
        *storeContextHandle = &s_context;
        return S_OK;
    }

    void WINAPI XStoreCloseContextHandle( XStoreContextHandle storeContextHandle ) override
    {
        TRACE( "iface %p, storeContextHandle %p\n", this, storeContextHandle );
    }

    HRESULT WINAPI XStoreQueryAssociatedProductsAsync( const XStoreContextHandle storeContextHandle, XStoreProductKind productKinds, UINT32 maxItemsToRetrievePerPage, XAsyncBlock *async ) override
    {
        TRACE( "iface %p, storeContextHandle %p, productKinds %#x, async %p\n", this, storeContextHandle, (UINT32)productKinds, async );
        return FailAsync( async, (const void *)&s_context, "XStoreQueryAssociatedProductsAsync" );
    }

    HRESULT WINAPI XStoreQueryAssociatedProductsResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        TRACE( "iface %p, async %p, productQueryHandle %p\n", this, async, productQueryHandle );
        if ( productQueryHandle ) *productQueryHandle = nullptr;
        return E_GAMESTORE_NETWORK_ERROR;
    }

    HRESULT WINAPI XStoreQueryProductsAsync( const XStoreContextHandle storeContextHandle, XStoreProductKind productKinds, const char **storeIds, SIZE_T storeIdsCount, const char **actionFilters, SIZE_T actionFiltersCount, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryProductsResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryEntitledProductsAsync( const XStoreContextHandle storeContextHandle, XStoreProductKind productKinds, UINT32 maxItemsToRetrievePerPage, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryEntitledProductsResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryProductForCurrentGameAsync( const XStoreContextHandle storeContextHandle, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryProductForCurrentGameResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryProductForPackageAsync( const XStoreContextHandle storeContextHandle, XStoreProductKind productKinds, const char *packageIdentifier, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryProductForPackageResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreEnumerateProductsQuery( const XStoreProductQueryHandle productQueryHandle, void *context, XStoreProductQueryCallback *callback ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XStoreProductsQueryHasMorePages( const XStoreProductQueryHandle productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XStoreProductsQueryNextPageAsync( const XStoreProductQueryHandle productQueryHandle, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreProductsQueryNextPageResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    void WINAPI XStoreCloseProductsQueryHandle( XStoreProductQueryHandle productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
    }

    HRESULT WINAPI XStoreAcquireLicenseForPackageAsync( const XStoreProductQueryHandle productQueryHandle, const char *packageIdentifier, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreAcquireLicenseForPackageResult( XAsyncBlock *async, XStoreLicenseHandle *storeLicenseHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XStoreIsLicenseValid( const XStoreLicenseHandle storeLicenseHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    void WINAPI XStoreCloseLicenseHandle( XStoreLicenseHandle storeLicenseHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
    }

    HRESULT WINAPI XStoreCanAcquireLicenseForStoreIdAsync( const XStoreContextHandle storeContextHandle, const char *storeProductId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreCanAcquireLicenseForStoreIdResult( XAsyncBlock *async, XStoreCanAcquireLicenseResult *storeCanAcquireLicense ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreCanAcquireLicenseForPackageAsync( const XStoreContextHandle storeContextHandle, const char *packageIdentifier, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreCanAcquireLicenseForPackageResult( XAsyncBlock *async, XStoreCanAcquireLicenseResult *storeCanAcquireLicense ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryGameLicenseAsync( const XStoreContextHandle storeContextHandle, XAsyncBlock *async ) override
    {
        TRACE( "iface %p, storeContextHandle %p, async %p\n", this, storeContextHandle, async );
        return FailAsync( async, (const void *)( &s_context + 1 ), "XStoreQueryGameLicenseAsync" );
    }

    HRESULT WINAPI XStoreQueryGameLicenseResult( XAsyncBlock *async, XStoreGameLicense *license ) override
    {
        TRACE( "iface %p, async %p, license %p\n", this, async, license );
        return E_GAMESTORE_NETWORK_ERROR;
    }

    HRESULT WINAPI XStoreQueryAddOnLicensesAsync( const XStoreContextHandle storeContextHandle, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryAddOnLicensesResultCount( XAsyncBlock *async, UINT32 *count ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryAddOnLicensesResult( XAsyncBlock *async, UINT32 count, XStoreAddonLicense addOnLicenses[] ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryConsumableBalanceRemainingAsync( const XStoreContextHandle storeContextHandle, const char *storeProductId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryConsumableBalanceRemainingResult( XAsyncBlock *async, XStoreConsumableResult *consumableResult ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreReportConsumableFulfillmentAsync( const XStoreContextHandle storeContextHandle, const char *storeProductId, UINT32 quantity, GUID trackingId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreReportConsumableFulfillmentResult( XAsyncBlock *async, XStoreConsumableResult *consumableResult ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserCollectionsIdAsync( const XStoreContextHandle storeContextHandle, const char *serviceTicket, const char *publisherUserId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserCollectionsIdResultSize( XAsyncBlock *async, SIZE_T *size ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserCollectionsIdResult( XAsyncBlock *async, SIZE_T size, char *result ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserPurchaseIdAsync( const XStoreContextHandle storeContextHandle, const char *serviceTicket, const char *publisherUserId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserPurchaseIdResultSize( XAsyncBlock *async, SIZE_T *size ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreGetUserPurchaseIdResult( XAsyncBlock *async, SIZE_T size, char *result ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryLicenseTokenAsync( const XStoreContextHandle storeContextHandle, const char **productIds, SIZE_T productIdsCount, const char *customDeveloperString, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryLicenseTokenResultSize( XAsyncBlock *async, SIZE_T *size ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryLicenseTokenResult( XAsyncBlock *async, SIZE_T size, char *result ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI __PADDING__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI __PADDING_2__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI __PADDING_3__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowPurchaseUIAsync( const XStoreContextHandle storeContextHandle, const char *storeId, const char *name, const char *extendedJsonData, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowPurchaseUIResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowRateAndReviewUIAsync( const XStoreContextHandle storeContextHandle, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowRateAndReviewUIResult( XAsyncBlock *async, XStoreRateAndReviewResult *result ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowRedeemTokenUIAsync( const XStoreContextHandle storeContextHandle, const char *token, const char **allowedStoreIds, SIZE_T allowedStoreIdsCount, BOOLEAN disallowCsvRedemption, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowRedeemTokenUIResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryGameAndDlcPackageUpdatesAsync( const XStoreContextHandle storeContextHandle, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryGameAndDlcPackageUpdatesResultCount( XAsyncBlock *async, UINT32 *count ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryGameAndDlcPackageUpdatesResult( XAsyncBlock *async, UINT32 count, XStorePackageUpdate packageUpdates[] ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadPackageUpdatesAsync( const XStoreContextHandle storeContextHandle, const char **packageIdentifiers, SIZE_T packageIdentifiersCount, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadPackageUpdatesResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadAndInstallPackageUpdatesAsync( const XStoreContextHandle storeContextHandle, const char **packageIdentifiers, SIZE_T packageIdentifiersCount, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadAndInstallPackageUpdatesResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadAndInstallPackagesAsync( const XStoreContextHandle storeContextHandle, const char **storeIds, SIZE_T storeIdsCount, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadAndInstallPackagesResultCount( XAsyncBlock *async, UINT32 *count ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreDownloadAndInstallPackagesResult( XAsyncBlock *async, UINT32 count, char **packageIdentifiers ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryPackageIdentifier( const char *storeId, SIZE_T size, char *packageIdentifier ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreRegisterGameLicenseChanged( XStoreContextHandle storeContextHandle, XTaskQueueHandle queue, void *context, XStoreGameLicenseChangedCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XStoreUnregisterGameLicenseChanged( XStoreContextHandle storeContextHandle, XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XStoreRegisterPackageLicenseLost( XStoreLicenseHandle licenseHandle, XTaskQueueHandle queue, void *context, XStorePackageLicenseLostCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XStoreUnregisterPackageLicenseLost( XStoreLicenseHandle licenseHandle, XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    BOOLEAN WINAPI XStoreIsAvailabilityPurchasable( const XStoreAvailability availability ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XStoreAcquireLicenseForDurablesAsync( const XStoreContextHandle storeContextHandle, const char *storeId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreAcquireLicenseForDurablesResult( XAsyncBlock *async, XStoreLicenseHandle *storeLicenseHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowAssociatedProductsUIAsync( const XStoreContextHandle storeContextHandle, const char *storeId, XStoreProductKind productKinds, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowAssociatedProductsUIResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowProductPageUIAsync( const XStoreContextHandle storeContextHandle, const char *storeId, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowProductPageUIResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryAssociatedProductsForStoreIdAsync( const XStoreContextHandle storeContextHandle, const char *storeId, XStoreProductKind productKinds, UINT32 maxItemsToRetrievePerPage, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryAssociatedProductsForStoreIdResult( XAsyncBlock *async, XStoreProductQueryHandle *productQueryHandle ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryPackageUpdatesAsync( XStoreContextHandle storeContextHandle, const char **packageIdentifiers, SIZE_T packageIdentifiersCount, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryPackageUpdatesResultCount( XAsyncBlock *async, UINT32 *count ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreQueryPackageUpdatesResult( XAsyncBlock *async, UINT32 count, XStorePackageUpdate packageUpdates[] ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowGiftingUIAsync( XStoreContextHandle storeContextHandle, const char *storeId, const char *name, const char *extendedJsonData, XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XStoreShowGiftingUIResult( XAsyncBlock *async ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

private:
    std::atomic_long ref{ 1 };
};

static XStoreImpl g_x_store;

IXStoreImpl6 *x_store = static_cast<IXStoreImpl6 *>( &g_x_store );
