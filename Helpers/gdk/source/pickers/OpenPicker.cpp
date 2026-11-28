/*
 * gdkpickers: Microsoft.Windows.Storage.Pickers.FileOpenPicker (WinAppSDK), shown as Wine's GetOpenFileNameW.
 *
 * IFileOpenPicker ported from BedrockOnLinux patch 0001, Copyright (c) 2026 BedrockOnLinux contributors (MIT License;
 * see LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "Dialog.h"

// The game: CreateInstance(WindowId), FileTypeFilter.ReplaceAll([".mcworld"] or [".png"]), PickSingleFileAsync.
static HRESULT STDMETHODCALLTYPE MsOpen_PickSingleFileAsync( void *iface, void **out )
{
    if ( !out ) return E_POINTER;
    Picker *picker = PickerOf( iface );
    DialogRequest request;
    request.owner = picker->Owner();
    request.filter = OpenFilter( ReadStrings( static_cast<IUnknown *>( picker->types->Default() ) ) );
    AsyncOp *op = CreateAsyncOp( picker->kind + " PickSingleFileAsync", &PickFileOperation );
    *out = op->Default();
    CALL( Self( iface ), 13, " -> %s %u (Wine's open dialog)", PickFileOperation.name, op->id );
    StartDialog( op, std::move( request ) );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE MsOpen_PickMultipleFilesAsync( void *iface, void **op )
{
    return StartUnservedPick( iface, 14, &PickFilesOperation, op );
}

// Patch 0001: 6 ViewMode, 8 SuggestedStartLocation (default 9, Unspecified), 10 CommitButtonText, 12 FileTypeFilter,
// 13 PickSingleFileAsync, 14 PickMultipleFilesAsync. The dialog always starts in Downloads.
static const void *const MsOpenVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)GetEnum<6, 0>, (const void *)PutEnum<6>, (const void *)GetEnum<8, 9>,
    (const void *)PutEnum<8>, (const void *)GetString<10>, (const void *)PutString<10>, (const void *)GetTypes<12>,
    (const void *)MsOpen_PickSingleFileAsync, (const void *)MsOpen_PickMultipleFilesAsync,
};
static const char *const MsOpenNames[] =
{
    INSPECTABLE_NAMES, "get_ViewMode", "put_ViewMode", "get_SuggestedStartLocation", "put_SuggestedStartLocation",
    "get_CommitButtonText", "put_CommitButtonText", "get_FileTypeFilter", "PickSingleFileAsync", "PickMultipleFilesAsync",
};

const InterfaceInfo MsOpenInfo = INFO( "IFileOpenPicker",
    ( GUID{ 0x9d00f175, 0xc783, 0x51bd, { 0x8c, 0x93, 0xfb, 0x63, 0x69, 0x5d, 0x3a, 0xbc } } ), MsOpenVtbl, MsOpenNames );
