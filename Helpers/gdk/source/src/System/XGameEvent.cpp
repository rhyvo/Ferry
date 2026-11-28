/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XGameEvent
 *
 * Interface layout from the xgameruntime IDL (include/xgameevent.idl, Wine's xgameruntime; the BedrockOnLinux
 * patches 0001 and 0012 do not define this part). Ported by Rhyvo, MIT/LGPL-2.1.
 *
 * No service backs this component. It exists so a title finds a XGameEvent object at all and gets an honest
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

class XGameEventImpl :
    public IXGameEventImpl
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if ( !out ) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IXGameEventImpl ) )
        {
            AddRef();
            *out = static_cast<IXGameEventImpl *>( this );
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

    HRESULT WINAPI XGameEventWrite( XUserHandle user, const char *serviceConfigId, const char *playSessionId, const char *eventName, const char *dimensionsJson, const char *measurementsJson ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

private:
    std::atomic_long ref{ 1 };
};

static XGameEventImpl g_x_game_event;

IXGameEventImpl *x_game_event = static_cast<IXGameEventImpl *>( &g_x_game_event );
