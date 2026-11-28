/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XPackage
 *
 * Interface layout from the xgameruntime IDL (include/xpackage.idl, Wine's xgameruntime; the BedrockOnLinux
 * patches 0001 and 0012 do not define this part). Ported by Rhyvo, MIT/LGPL-2.1.
 *
 * No service backs this component. It exists so a title finds a XPackage object at all and gets an honest
 * "not available" answer instead of CLASS_E_CLASSNOTAVAILABLE: sync methods return E_NOTIMPL, async ones complete
 * asynchronously with E_NOTIMPL, register methods return E_NOTIMPL, BOOLEAN ones FALSE.
 *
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

#include "NotAvailable.h"

static char s_identity[2];

class XPackageImpl :
    public IXPackageImpl4
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if ( !out ) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IXPackageImpl ) ||
             iid == __uuidof( IXPackageImpl2 ) ||
             iid == __uuidof( IXPackageImpl3 ) ||
             iid == __uuidof( IXPackageImpl4 ) )
        {
            AddRef();
            *out = static_cast<IXPackageImpl4 *>( this );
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

    HRESULT WINAPI XPackageGetKind( const char *packageIdentifier, XPackageKind *kind ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageEnumeratePackages( XPackageKind kind, XPackageEnumerationScope scope, void *context, XPackageEnumerationCallback *callback ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageRegisterPackageInstalled( XTaskQueueHandle queue, void *context, XPackageInstalledCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageMountWithUiAsync( const char *packageIdentifier, XAsyncBlock *async ) override
    {
        FIXME( "%s: not available, failing asynchronously\n", __func__ );
        return FailAsync( async, (const void *)&s_identity[1], "XPackageMountWithUiAsync" );
    }

    HRESULT WINAPI XPackageMountWithUiResult( XAsyncBlock *async, XPackageMountHandle *mount ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageGetCurrentProcessPackageIdentifier( SIZE_T bufferSize, char *buffer ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XPackageIsPackagedProcess(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XPackageCreateInstallationMonitor( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[], UINT32 minimumUpdateIntervalMs, XTaskQueueHandle queue, XPackageInstallationMonitorHandle *installationMonitor ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    void WINAPI XPackageCloseInstallationMonitorHandle( XPackageInstallationMonitorHandle installationMonitor ) override
    {
        FIXME( "%s not implemented\n", __func__ );
    }

    void WINAPI XPackageGetInstallationProgress( XPackageInstallationMonitorHandle installationMonitor, XPackageInstallationProgress *progress ) override
    {
        FIXME( "%s not implemented\n", __func__ );
    }

    BOOLEAN WINAPI XPackageUpdateInstallationMonitor( XPackageInstallationMonitorHandle installationMonitor ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XPackageRegisterInstallationProgressChanged( XPackageInstallationMonitorHandle installationMonitor, void *context, XPackageInstallationProgressCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XPackageUnregisterInstallationProgressChanged( XPackageInstallationMonitorHandle installationMonitor, XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI XPackageGetUserLocale( SIZE_T localeSize, char *locale ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageFindChunkAvailability( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[], XPackageChunkAvailability *availability ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageEnumerateChunkAvailability( const char *packageIdentifier, XPackageChunkSelectorType type, void *context, XPackageChunkAvailabilityCallback *callback ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageChangeChunkInstallOrder( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[] ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageInstallChunks( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector *selectors, UINT32 minimumUpdateIntervalMs, BOOLEAN suppressUserConfirmation, XTaskQueueHandle queue, XPackageInstallationMonitorHandle *installationMonitor ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageInstallChunksAsync( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[], UINT32 minimumUpdateIntervalMs, BOOLEAN suppressUserConfirmation, XAsyncBlock *asyncBlock ) override
    {
        FIXME( "%s: not available, failing asynchronously\n", __func__ );
        return FailAsync( asyncBlock, (const void *)&s_identity[0], "XPackageInstallChunksAsync" );
    }

    HRESULT WINAPI XPackageInstallChunksResult( XAsyncBlock *asyncBlock, XPackageInstallationMonitorHandle *installationMonitor ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageEstimateDownloadSize( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[], UINT64 *downloadSize, BOOLEAN *shouldPresentUserConfirmation ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageUninstallChunks( const char *packageIdentifier, UINT32 selectorCount, XPackageChunkSelector selectors[] ) override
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

    BOOLEAN WINAPI XPackageUnregisterPackageInstalled( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

    HRESULT WINAPI __PADDING_3__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageGetMountPathSize( XPackageMountHandle mount, SIZE_T *pathSize ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageGetMountPath( XPackageMountHandle mount, SIZE_T pathSize, char *path ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    void WINAPI XPackageCloseMountHandle( XPackageMountHandle mount ) override
    {
        FIXME( "%s not implemented\n", __func__ );
    }

    HRESULT WINAPI __PADDING_4__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageGetWriteStats( XPackageWriteStats *writeStats ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI __PADDING_5__(  ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageUninstallUWPInstance( const char *packageName ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XPackageEnumerateFeatures( const char *packageIdentifier, void *context, XPackageFeatureEnumerationCallback *callback ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    BOOLEAN WINAPI XPackageUninstallPackage( const char *packageIdentifier ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return FALSE;
    }

private:
    std::atomic_long ref{ 1 };
};

static XPackageImpl g_x_package;

IXPackageImpl4 *x_package = static_cast<IXPackageImpl4 *>( &g_x_package );
