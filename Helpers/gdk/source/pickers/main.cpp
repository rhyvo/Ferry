/*
 * gdkpickers: Microsoft.Windows.Storage.Pickers for GDK games under Wine
 *  combase finds this DLL by class name (HKLM\Software\Microsoft\WindowsRuntime\ActivatableClassId\<class>, DllPath)
 *  and asks it for the class factory.
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "Trace.h"

static const PickerShape *const Classes[] = { &MsFileOpenPicker, &MsFileSavePicker };

extern "C" HRESULT WINAPI DllGetActivationFactory( HSTRING classId, void **factory )
{
    if ( !factory ) return E_INVALIDARG;
    *factory = nullptr;
    const WCHAR *name = WindowsGetStringRawBuffer( classId, nullptr );
    for ( const PickerShape *shape : Classes )
    {
        if ( wcscmp( name, shape->className ) ) continue;
        *factory = CreateFactory( shape )->Default();
        LOG( "%s -> factory (IActivationFactory)", Utf8( classId ).c_str() );
        return S_OK;
    }
    LOG( "%s -> CLASS_E_CLASSNOTAVAILABLE", Utf8( classId ).c_str() );
    return CLASS_E_CLASSNOTAVAILABLE;
}

// Pick operations finish on worker threads that run this DLL's code, so it stays loaded.
extern "C" HRESULT WINAPI DllCanUnloadNow( void )
{
    return S_FALSE;
}
