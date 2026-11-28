/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XAccessibility
 *
 * Interface layout from the xgameruntime IDL (include/xaccessibility.idl, Wine's xgameruntime; the BedrockOnLinux
 * patches 0001 and 0012 do not define this part). Ported by Rhyvo, MIT/LGPL-2.1.
 *
 * No service backs this component. It exists so a title finds a XAccessibility object at all and gets an honest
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

class XAccessibilityImpl :
    public IXAccessibilityImpl2
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        TRACE( "iface %p, iid %s, out %p.\n", this, debugstr_guid( &iid ), out );

        if ( !out ) return E_POINTER;
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IXAccessibilityImpl ) ||
             iid == __uuidof( IXAccessibilityImpl2 ) )
        {
            AddRef();
            *out = static_cast<IXAccessibilityImpl2 *>( this );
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

    HRESULT WINAPI XClosedCaptionGetProperties( XClosedCaptionProperties *props ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XClosedCaptionSetEnabled( BOOLEAN enabled ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XHighContrastGetMode( XHighContrastMode *mode ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextSetPositionHint( XSpeechToTextPositionHint position ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextSendString( const char *speakerName, const char *content, XSpeechToTextType type ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerEnumerateInstalledVoices( void *context, XSpeechSynthesizerInstalledVoicesCallback *callback ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerCreate( XSpeechSynthesizerHandle *speechSynthesizer ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerCloseHandle( XSpeechSynthesizerHandle speechSynthesizer ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerSetDefaultVoice( XSpeechSynthesizerHandle speechSynthesizer ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerSetCustomVoice( XSpeechSynthesizerHandle speechSynthesizer, const char *voiceId ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerCreateStreamFromText( XSpeechSynthesizerHandle speechSynthesizer, const char *text, XSpeechSynthesizerStreamHandle *speechSynthesisStream ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerCloseStreamHandle( XSpeechSynthesizerStreamHandle speechSynthesisStream ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerGetStreamDataSize( XSpeechSynthesizerStreamHandle speechSynthesisStream, SIZE_T *bufferSize ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerGetStreamData( XSpeechSynthesizerStreamHandle speechSynthesisStream, SIZE_T bufferSize, void *buffer, SIZE_T *bufferUsed ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextBeginHypothesisString( const char *speakerName, const char *content, XSpeechToTextType type, UINT32 *hypothesisId ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextUpdateHypothesisString( UINT32 hypothesisId, const char *content ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextFinalizeHypothesisString( UINT32 hypothesisId, const char *content ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechToTextCancelHypothesisString( UINT32 hypothesisId ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

    HRESULT WINAPI XSpeechSynthesizerCreateStreamFromSsml( XSpeechSynthesizerHandle speechSynthesizer, const char *ssml, XSpeechSynthesizerStreamHandle *speechSynthesisStream ) override
    {
        FIXME( "%s not implemented\n", __func__ );
        return E_NOTIMPL;
    }

private:
    std::atomic_long ref{ 1 };
};

static XAccessibilityImpl g_x_accessibility;

IXAccessibilityImpl2 *x_accessibility = static_cast<IXAccessibilityImpl2 *>( &g_x_accessibility );
