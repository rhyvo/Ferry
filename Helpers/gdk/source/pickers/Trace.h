/*
 * gdkpickers: Microsoft.Windows.Storage.Pickers for GDK games under Wine
 *  The shared base: logging, refcounted objects that log every QueryInterface and every vtable slot call, the
 *  FileTypeFilter / FileTypeChoices collections, the picker properties and the class factories.
 *
 * Interface shapes ported from BedrockOnLinux patches 0001 (FileOpenPicker, PickFileResult, the WindowId factory)
 * and 0010 (FileTypeChoices), Copyright (c) 2026 BedrockOnLinux contributors (MIT License;
 * see LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#ifndef GDKPICKERS_TRACE_H
#define GDKPICKERS_TRACE_H

#include <windows.h>
#include <inspectable.h>
#include <winstring.h>

#include <map>
#include <string>
#include <utility>
#include <vector>

#define E_ILLEGAL_STATE_CHANGE          ((HRESULT)0x8000000D)
#define E_ILLEGAL_METHOD_CALL           ((HRESULT)0x8000000E)
#define E_ILLEGAL_DELEGATE_ASSIGNMENT   ((HRESULT)0x80000018)

// xgameruntime's log style: "[tid] (info) File.cpp::Func message", to stderr.
void PickerLog( const char *file, const char *function, const char *fmt, ... ) __attribute__(( format( printf, 3, 4 ) ));
#define LOG( fmt, ... ) PickerLog( __FILE_NAME__, __FUNCTION__, fmt "\n", ##__VA_ARGS__ )

std::string Utf8( HSTRING value );
std::string Utf8( const std::wstring &value );
std::string GuidText( REFIID iid );
std::wstring Wide( HSTRING value );

struct TraceObject;

// One interface an object answers: its IID, its vtable and a name per slot for the log.
struct InterfaceInfo
{
    const char *name;
    GUID iid;
    const void *const *vtbl;
    const char *const *slots;   // slot names, indexed by slot
    UINT32 slotCount;
    bool inspectable = true;    // false for a classic COM interface (IUnknown-based, left out of GetIids)
};

// What an interface pointer points at.
struct Iface
{
    const void *const *vtbl;
    TraceObject *owner;
    const InterfaceInfo *info;
};

// A refcounted, agile object answering IUnknown, IInspectable, IAgileObject and its own interfaces (the first one is
// the default). Any other IID is logged and refused. `lock` guards the state of whatever derives from it.
struct TraceObject
{
    TraceObject( std::string kind, const WCHAR *className );
    virtual ~TraceObject();

    void Add( const InterfaceInfo *info );
    void *Default() { return &ifaces[0]; }
    HRESULT QueryInterface( REFIID iid, void **out );
    ULONG AddRef() { return InterlockedIncrement( &refs ); }
    ULONG Release();

    LONG refs = 1;
    std::string kind;           // names the object in the log
    const WCHAR *className;
    Iface ifaces[3] = {};
    UINT32 count = 0;
    CRITICAL_SECTION lock;
};

struct Locked
{
    explicit Locked( TraceObject *object ) : cs( &object->lock ) { EnterCriticalSection( cs ); }
    ~Locked() { LeaveCriticalSection( cs ); }
    Locked( const Locked & ) = delete;
    Locked &operator=( const Locked & ) = delete;
    CRITICAL_SECTION *cs;
};

inline Iface *Self( void *iface ) { return static_cast<Iface *>( iface ); }

inline const char *SlotName( Iface *self, UINT32 slot )
{
    return slot < self->info->slotCount ? self->info->slots[slot] : "?";
}

// "<object> <interface> slot <n> <method><details>"
#define CALL( self, slot, fmt, ... ) \
    LOG( "%s %s slot %u %s" fmt, (self)->owner->kind.c_str(), (self)->info->name, (unsigned)(slot), SlotName( self, slot ), ##__VA_ARGS__ )

HRESULT STDMETHODCALLTYPE Unk_QueryInterface( void *iface, REFIID iid, void **out );
ULONG STDMETHODCALLTYPE Unk_AddRef( void *iface );
ULONG STDMETHODCALLTYPE Unk_Release( void *iface );
HRESULT STDMETHODCALLTYPE Insp_GetIids( void *iface, ULONG *count, IID **iids );
HRESULT STDMETHODCALLTYPE Insp_GetRuntimeClassName( void *iface, HSTRING *name );
HRESULT STDMETHODCALLTYPE Insp_GetTrustLevel( void *iface, TrustLevel *level );

#define UNKNOWN_SLOTS (const void *)Unk_QueryInterface, (const void *)Unk_AddRef, (const void *)Unk_Release
#define INSPECTABLE_SLOTS UNKNOWN_SLOTS, (const void *)Insp_GetIids, (const void *)Insp_GetRuntimeClassName, \
    (const void *)Insp_GetTrustLevel
#define INSPECTABLE_NAMES "QueryInterface", "AddRef", "Release", "GetIids", "GetRuntimeClassName", "GetTrustLevel"
#define INFO( name, iid, vtbl, names ) { name, iid, vtbl, names, sizeof( names ) / sizeof( *names ) }

// A slot this DLL does not serve: logged, E_NOTIMPL.
HRESULT Unserved( void *iface, UINT32 slot, void **out = nullptr );

// ------------------------------------------------------------
// Collections
// ------------------------------------------------------------

// A new IVector<String> (FileTypeFilter), holding one reference.
TraceObject *CreateVector( std::string kind );
// A new IMap<String, IVector<String>> (FileTypeChoices), holding one reference.
TraceObject *CreateMap( std::string kind );
// The strings in any IVector<String> (slots 7 get_Size, 6 GetAt): ours or the caller's own.
std::vector<std::wstring> ReadStrings( IUnknown *vector );
// FileTypeChoices in insertion order: each name with its extensions.
std::vector<std::pair<std::wstring, std::vector<std::wstring>>> ReadChoices( TraceObject *map );

// ------------------------------------------------------------
// Pickers: properties kept under the object's lock
// ------------------------------------------------------------

// What a picker class looks like: its interfaces, its file-type collection and its factory.
struct PickerShape
{
    const WCHAR *className;
    const char *kind;                       // short name for the log
    const InterfaceInfo *picker;            // the default interface
    const InterfaceInfo *factory;           // the WindowId factory, or nullptr (IActivationFactory only)
    bool choicesMap;                        // FileTypeChoices (IMap) rather than FileTypeFilter (IVector)
};

extern const PickerShape MsFileOpenPicker, MsFileSavePicker;
// The picker interfaces, in OpenPicker.cpp and SavePicker.cpp.
extern const InterfaceInfo MsOpenInfo, MsSaveInfo;

struct Picker : TraceObject
{
    using TraceObject::TraceObject;
    ~Picker() override;

    std::wstring String( UINT32 slot );     // a string property by its getter slot ("" when unset)
    HWND Owner();                           // the WindowId HWND, while it is still a window

    std::map<UINT32, HSTRING> strings;      // by getter slot
    std::map<UINT32, INT32> enums;
    TraceObject *types = nullptr;           // FileTypeFilter or FileTypeChoices; set at creation
    UINT64 window = 0;                      // WindowId from the factory
};

inline Picker *PickerOf( void *iface ) { return static_cast<Picker *>( Self( iface )->owner ); }

// Get is slot Get, put is slot Get + 1.
template <UINT32 Get> HRESULT STDMETHODCALLTYPE GetString( void *iface, HSTRING *value )
{
    if ( !value ) return E_POINTER;
    Picker *picker = PickerOf( iface );
    HRESULT hr;
    {
        Locked hold( picker );
        auto found = picker->strings.find( Get );
        hr = WindowsDuplicateString( found == picker->strings.end() ? nullptr : found->second, value );
    }
    CALL( Self( iface ), Get, " -> \"%s\"", Utf8( *value ).c_str() );
    return hr;
}

template <UINT32 Get> HRESULT STDMETHODCALLTYPE PutString( void *iface, HSTRING value )
{
    Picker *picker = PickerOf( iface );
    HSTRING copy = nullptr;
    HRESULT hr = WindowsDuplicateString( value, &copy );
    if ( SUCCEEDED( hr ) )
    {
        Locked hold( picker );
        WindowsDeleteString( picker->strings[Get] );
        picker->strings[Get] = copy;
    }
    CALL( Self( iface ), Get + 1, " (\"%s\") -> %#lx", Utf8( value ).c_str(), hr );
    return hr;
}

template <UINT32 Get, INT32 Default> HRESULT STDMETHODCALLTYPE GetEnum( void *iface, INT32 *value )
{
    if ( !value ) return E_POINTER;
    Picker *picker = PickerOf( iface );
    {
        Locked hold( picker );
        auto found = picker->enums.find( Get );
        *value = found == picker->enums.end() ? Default : found->second;
    }
    CALL( Self( iface ), Get, " -> %d", *value );
    return S_OK;
}

template <UINT32 Get> HRESULT STDMETHODCALLTYPE PutEnum( void *iface, INT32 value )
{
    Picker *picker = PickerOf( iface );
    {
        Locked hold( picker );
        picker->enums[Get] = value;
    }
    CALL( Self( iface ), Get + 1, " (%d) -> 0", value );
    return S_OK;
}

template <UINT32 Get> HRESULT STDMETHODCALLTYPE GetTypes( void *iface, void **value )
{
    if ( !value ) return E_POINTER;
    TraceObject *types = PickerOf( iface )->types;
    types->AddRef();
    *value = types->Default();
    CALL( Self( iface ), Get, " -> %s", types->ifaces[0].info->name );
    return S_OK;
}

// A factory for the class, holding one reference; its default interface is IActivationFactory.
TraceObject *CreateFactory( const PickerShape *shape );

#endif
