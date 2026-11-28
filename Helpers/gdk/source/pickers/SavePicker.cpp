/*
 * gdkpickers: Microsoft.Windows.Storage.Pickers.FileSavePicker (WinAppSDK), shown as Wine's GetSaveFileNameW.
 *
 * The WinAppSDK IFileSavePicker is not in the BedrockOnLinux patches: its IID and slot order were read from the
 * game's own Microsoft.WindowsAppRuntime.dll (class GetIids, constructor and vtable).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "Dialog.h"

// The game: CreateInstance(WindowId), put_SuggestedFileName("My World"), FileTypeChoices.Insert("Minecraft World",
// [".mcworld"]), put_DefaultFileExtension(".mcworld"), PickSaveFileAsync.
static HRESULT STDMETHODCALLTYPE MsSave_PickSaveFileAsync( void *iface, void **out )
{
    if ( !out ) return E_POINTER;
    Picker *picker = PickerOf( iface );
    auto choices = ReadChoices( picker->types );
    DialogRequest request;
    request.save = true;
    request.owner = picker->Owner();
    request.filter = SaveFilter( choices );
    request.fileName = picker->String( 13 );
    request.defaultExtension = SaveExtension( picker->String( 11 ), choices );
    AsyncOp *op = CreateAsyncOp( picker->kind + " PickSaveFileAsync", &PickFileOperation );
    *out = op->Default();
    CALL( Self( iface ), 17, " -> %s %u (Wine's save dialog)", PickFileOperation.name, op->id );
    StartDialog( op, std::move( request ) );
    return S_OK;
}

// Microsoft.WindowsAppRuntime.dll's IFileSavePicker vtable: 6 SuggestedStartLocation (constructor default 9,
// Unspecified), 8 CommitButtonText, 10 FileTypeChoices, 11 DefaultFileExtension (the live trace confirmed it with
// ".mcworld"), 13 SuggestedFileName, 15 SuggestedFolder, 17 PickSaveFileAsync. The dialog always starts in Downloads.
static const void *const MsSaveVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)GetEnum<6, 9>, (const void *)PutEnum<6>, (const void *)GetString<8>,
    (const void *)PutString<8>, (const void *)GetTypes<10>, (const void *)GetString<11>, (const void *)PutString<11>,
    (const void *)GetString<13>, (const void *)PutString<13>, (const void *)GetString<15>, (const void *)PutString<15>,
    (const void *)MsSave_PickSaveFileAsync,
};
static const char *const MsSaveNames[] =
{
    INSPECTABLE_NAMES, "get_SuggestedStartLocation", "put_SuggestedStartLocation", "get_CommitButtonText",
    "put_CommitButtonText", "get_FileTypeChoices", "get_DefaultFileExtension", "put_DefaultFileExtension",
    "get_SuggestedFileName", "put_SuggestedFileName", "get_SuggestedFolder", "put_SuggestedFolder", "PickSaveFileAsync",
};

const InterfaceInfo MsSaveInfo = INFO( "IFileSavePicker (WinAppSDK)",
    ( GUID{ 0x79f1f4df, 0x741b, 0x59b2, { 0xaa, 0x06, 0xfe, 0x9a, 0xc8, 0x17, 0xb7, 0xdd } } ), MsSaveVtbl, MsSaveNames );
