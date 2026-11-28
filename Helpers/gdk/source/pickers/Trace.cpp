/*
 * gdkpickers: Microsoft.Windows.Storage.Pickers for GDK games under Wine
 *  The shared base: every QueryInterface and every slot call is logged; FileTypeFilter / FileTypeChoices; the
 *  picker properties; the class factories.
 *
 * Interface shapes ported from BedrockOnLinux patches 0001 (IFileOpenPicker, IFileOpenPickerFactory) and 0010
 * (FileTypeChoices), Copyright (c) 2026
 * BedrockOnLinux contributors (MIT License; see LICENSES/BedrockOnLinux-MIT.txt). The WinAppSDK IFileSavePicker and
 * IFileSavePickerFactory are not in the patches: their IIDs and slot order were read from the game's own
 * Microsoft.WindowsAppRuntime.dll (factory and class GetIids, class constructor and vtable).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "Trace.h"

#include <cstdarg>
#include <cstdio>

// ------------------------------------------------------------
// Logging
// ------------------------------------------------------------

void PickerLog( const char *file, const char *function, const char *fmt, ... )
{
    char message[1024], line[1280];
    va_list ap;
    va_start( ap, fmt );
    vsnprintf( message, sizeof( message ), fmt, ap );
    va_end( ap );
    int length = snprintf( line, sizeof( line ), "[%lu] (info) %s::%s %s", GetCurrentThreadId(), file, function, message );
    if ( length >= (int)sizeof( line ) )
    {
        length = sizeof( line ) - 1;
        line[length - 1] = '\n';
    }
    DWORD written;
    WriteFile( GetStdHandle( STD_ERROR_HANDLE ), line, length, &written, nullptr );
}

static std::string Utf8( const WCHAR *text, UINT32 length )
{
    int size = length ? WideCharToMultiByte( CP_UTF8, 0, text, (int)length, nullptr, 0, nullptr, nullptr ) : 0;
    std::string out( size, '\0' );
    if ( size ) WideCharToMultiByte( CP_UTF8, 0, text, (int)length, out.data(), size, nullptr, nullptr );
    return out;
}

std::string Utf8( HSTRING value )
{
    UINT32 length = 0;
    const WCHAR *text = WindowsGetStringRawBuffer( value, &length );
    return Utf8( text, length );
}

std::string Utf8( const std::wstring &value ) { return Utf8( value.data(), (UINT32)value.size() ); }

std::wstring Wide( HSTRING value )
{
    UINT32 length = 0;
    const WCHAR *text = WindowsGetStringRawBuffer( value, &length );
    return std::wstring( text, length );
}

std::string GuidText( REFIID id )
{
    char text[40];
    snprintf( text, sizeof( text ), "{%08lx-%04x-%04x-%02x%02x-%02x%02x%02x%02x%02x%02x}", (unsigned long)id.Data1,
              id.Data2, id.Data3, id.Data4[0], id.Data4[1], id.Data4[2], id.Data4[3], id.Data4[4], id.Data4[5],
              id.Data4[6], id.Data4[7] );
    return text;
}

static constexpr GUID IUnknownId = { 0x00000000, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } };
static constexpr GUID IInspectableId = { 0xaf86e2e0, 0xb12d, 0x4c6a, { 0x9c, 0x5a, 0xd7, 0xaa, 0x65, 0x10, 0x1e, 0x90 } };
static constexpr GUID IAgileObjectId = { 0x94ea2b94, 0xe9cc, 0x49e0, { 0xc0, 0xff, 0xee, 0x64, 0xca, 0x8f, 0x5b, 0x90 } };

// IIDs the log names when an object is asked for them (Wine's objidl/weakreference/asyncinfo headers).
static const struct { GUID iid; const char *name; } KnownIids[] =
{
    { IUnknownId, "IUnknown" },
    { IInspectableId, "IInspectable" },
    { IAgileObjectId, "IAgileObject" },
    { { 0x00000003, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IMarshal" },
    { { 0x00000018, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IStdMarshalInfo" },
    { { 0x00000019, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IExternalConnection" },
    { { 0x00000035, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IActivationFactory" },
    { { 0x00000036, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IAsyncInfo" },
    { { 0x00000038, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }, "IWeakReferenceSource" },
    { { 0xecc8691b, 0xc1db, 0x4dc0, { 0x85, 0x5e, 0x65, 0xf6, 0xc5, 0x51, 0xaf, 0x49 } }, "INoMarshal" },
};

static const char *KnownName( REFIID iid )
{
    for ( auto &known : KnownIids )
        if ( IsEqualGUID( iid, known.iid ) ) return known.name;
    return "unknown";
}

// ------------------------------------------------------------
// TraceObject and the IUnknown/IInspectable slots every interface shares
// ------------------------------------------------------------

TraceObject::TraceObject( std::string kind, const WCHAR *className ) : kind( std::move( kind ) ), className( className )
{
    InitializeCriticalSection( &lock );
}

TraceObject::~TraceObject() { DeleteCriticalSection( &lock ); }

void TraceObject::Add( const InterfaceInfo *info )
{
    ifaces[count++] = { info->vtbl, this, info };
}

HRESULT TraceObject::QueryInterface( REFIID iid, void **out )
{
    if ( !out ) return E_POINTER;
    *out = nullptr;
    Iface *found = nullptr;
    if ( IsEqualGUID( iid, IUnknownId ) || IsEqualGUID( iid, IInspectableId ) || IsEqualGUID( iid, IAgileObjectId ) )
        found = &ifaces[0];
    for ( UINT32 i = 0; !found && i < count; i++ )
        if ( IsEqualGUID( iid, ifaces[i].info->iid ) ) found = &ifaces[i];

    if ( !found )
    {
        LOG( "%s QueryInterface %s (%s) -> E_NOINTERFACE", kind.c_str(), GuidText( iid ).c_str(), KnownName( iid ) );
        return E_NOINTERFACE;
    }
    AddRef();
    *out = found;
    LOG( "%s QueryInterface %s (%s) -> answered as %s", kind.c_str(), GuidText( iid ).c_str(),
         found->info && IsEqualGUID( iid, found->info->iid ) ? found->info->name : KnownName( iid ), found->info->name );
    return S_OK;
}

ULONG TraceObject::Release()
{
    ULONG left = InterlockedDecrement( &refs );
    if ( !left ) delete this;
    return left;
}

HRESULT STDMETHODCALLTYPE Unk_QueryInterface( void *iface, REFIID iid, void **out )
{
    return Self( iface )->owner->QueryInterface( iid, out );
}

ULONG STDMETHODCALLTYPE Unk_AddRef( void *iface ) { return Self( iface )->owner->AddRef(); }
ULONG STDMETHODCALLTYPE Unk_Release( void *iface ) { return Self( iface )->owner->Release(); }

HRESULT STDMETHODCALLTYPE Insp_GetIids( void *iface, ULONG *count, IID **iids )
{
    TraceObject *object = Self( iface )->owner;
    if ( !count || !iids ) return E_POINTER;
    *iids = (IID *)CoTaskMemAlloc( sizeof( IID ) * object->count );
    if ( !*iids ) return E_OUTOFMEMORY;
    *count = 0;
    for ( UINT32 i = 0; i < object->count; i++ )
        if ( object->ifaces[i].info->inspectable ) ( *iids )[( *count )++] = object->ifaces[i].info->iid;
    CALL( Self( iface ), 3, " -> %lu iid(s)", *count );
    return S_OK;
}

HRESULT STDMETHODCALLTYPE Insp_GetRuntimeClassName( void *iface, HSTRING *name )
{
    TraceObject *object = Self( iface )->owner;
    if ( !name ) return E_POINTER;
    HRESULT hr = WindowsCreateString( object->className, (UINT32)wcslen( object->className ), name );
    CALL( Self( iface ), 4, " -> \"%s\" %#lx", Utf8( *name ).c_str(), hr );
    return hr;
}

HRESULT STDMETHODCALLTYPE Insp_GetTrustLevel( void *iface, TrustLevel *level )
{
    if ( !level ) return E_POINTER;
    *level = BaseTrust;
    CALL( Self( iface ), 5, " -> BaseTrust" );
    return S_OK;
}

HRESULT Unserved( void *iface, UINT32 slot, void **out )
{
    if ( out ) *out = nullptr;
    CALL( Self( iface ), slot, " -> E_NOTIMPL (not served)" );
    return E_NOTIMPL;
}

// ------------------------------------------------------------
// IVector<HSTRING>: FileTypeFilter, and the extension lists in FileTypeChoices
// ------------------------------------------------------------

struct TraceVector : TraceObject
{
    using TraceObject::TraceObject;
    ~TraceVector() override { for ( HSTRING item : items ) WindowsDeleteString( item ); }
    std::vector<HSTRING> items;
};

static TraceVector *VectorOf( void *iface ) { return static_cast<TraceVector *>( Self( iface )->owner ); }

static HRESULT STDMETHODCALLTYPE Vector_GetAt( void *iface, UINT32 index, HSTRING *value )
{
    if ( !value ) return E_POINTER;
    TraceVector *vector = VectorOf( iface );
    HRESULT hr;
    *value = nullptr;
    {
        Locked hold( vector );
        hr = index < vector->items.size() ? WindowsDuplicateString( vector->items[index], value ) : E_BOUNDS;
    }
    CALL( Self( iface ), 6, " (%u) -> \"%s\" %#lx", index, Utf8( *value ).c_str(), hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_get_Size( void *iface, UINT32 *size )
{
    if ( !size ) return E_POINTER;
    TraceVector *vector = VectorOf( iface );
    {
        Locked hold( vector );
        *size = (UINT32)vector->items.size();
    }
    CALL( Self( iface ), 7, " -> %u", *size );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Vector_GetView( void *iface, void **view ) { return Unserved( iface, 8, view ); }

static HRESULT STDMETHODCALLTYPE Vector_IndexOf( void *iface, HSTRING value, UINT32 *index, BOOLEAN *found )
{
    if ( !index || !found ) return E_POINTER;
    TraceVector *vector = VectorOf( iface );
    *index = 0;
    *found = FALSE;
    {
        Locked hold( vector );
        for ( UINT32 i = 0; i < vector->items.size(); i++ )
        {
            INT32 order = 1;
            WindowsCompareStringOrdinal( vector->items[i], value, &order );
            if ( !order ) { *index = i; *found = TRUE; break; }
        }
    }
    CALL( Self( iface ), 9, " (\"%s\") -> found %d at %u", Utf8( value ).c_str(), *found, *index );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Vector_SetAt( void *iface, UINT32 index, HSTRING value )
{
    TraceVector *vector = VectorOf( iface );
    HSTRING copy = nullptr;
    HRESULT hr = WindowsDuplicateString( value, &copy );
    if ( SUCCEEDED( hr ) )
    {
        Locked hold( vector );
        if ( index < vector->items.size() ) std::swap( vector->items[index], copy );
        else hr = E_BOUNDS;
    }
    WindowsDeleteString( copy );
    CALL( Self( iface ), 10, " (%u, \"%s\") -> %#lx", index, Utf8( value ).c_str(), hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_InsertAt( void *iface, UINT32 index, HSTRING value )
{
    TraceVector *vector = VectorOf( iface );
    HSTRING copy = nullptr;
    HRESULT hr = WindowsDuplicateString( value, &copy );
    if ( SUCCEEDED( hr ) )
    {
        Locked hold( vector );
        if ( index <= vector->items.size() ) { vector->items.insert( vector->items.begin() + index, copy ); copy = nullptr; }
        else hr = E_BOUNDS;
    }
    WindowsDeleteString( copy );
    CALL( Self( iface ), 11, " (%u, \"%s\") -> %#lx", index, Utf8( value ).c_str(), hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_RemoveAt( void *iface, UINT32 index )
{
    TraceVector *vector = VectorOf( iface );
    HSTRING removed = nullptr;
    HRESULT hr = E_BOUNDS;
    {
        Locked hold( vector );
        if ( index < vector->items.size() )
        {
            removed = vector->items[index];
            vector->items.erase( vector->items.begin() + index );
            hr = S_OK;
        }
    }
    WindowsDeleteString( removed );
    CALL( Self( iface ), 12, " (%u) -> %#lx", index, hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_Append( void *iface, HSTRING value )
{
    TraceVector *vector = VectorOf( iface );
    HSTRING copy = nullptr;
    HRESULT hr = WindowsDuplicateString( value, &copy );
    if ( SUCCEEDED( hr ) )
    {
        Locked hold( vector );
        vector->items.push_back( copy );
    }
    CALL( Self( iface ), 13, " (\"%s\") -> %#lx", Utf8( value ).c_str(), hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_RemoveAtEnd( void *iface )
{
    TraceVector *vector = VectorOf( iface );
    HSTRING removed = nullptr;
    HRESULT hr = E_BOUNDS;
    {
        Locked hold( vector );
        if ( !vector->items.empty() )
        {
            removed = vector->items.back();
            vector->items.pop_back();
            hr = S_OK;
        }
    }
    WindowsDeleteString( removed );
    CALL( Self( iface ), 14, " -> %#lx", hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Vector_Clear( void *iface )
{
    TraceVector *vector = VectorOf( iface );
    std::vector<HSTRING> removed;
    {
        Locked hold( vector );
        removed.swap( vector->items );
    }
    for ( HSTRING item : removed ) WindowsDeleteString( item );
    CALL( Self( iface ), 15, " -> 0" );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Vector_GetMany( void *iface, UINT32 start, UINT32 capacity, HSTRING *out, UINT32 *actual )
{
    if ( !actual || ( capacity && !out ) ) return E_POINTER;
    TraceVector *vector = VectorOf( iface );
    *actual = 0;
    {
        Locked hold( vector );
        for ( UINT32 i = start; i < vector->items.size() && *actual < capacity; i++ )
            WindowsDuplicateString( vector->items[i], &out[( *actual )++] );
    }
    CALL( Self( iface ), 16, " (%u, %u) -> %u", start, capacity, *actual );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Vector_ReplaceAll( void *iface, UINT32 count, HSTRING *values )
{
    if ( count && !values ) return E_POINTER;
    TraceVector *vector = VectorOf( iface );
    std::vector<HSTRING> copies;
    std::string list;
    for ( UINT32 i = 0; i < count; i++ )
    {
        HSTRING copy = nullptr;
        if ( SUCCEEDED( WindowsDuplicateString( values[i], &copy ) ) ) copies.push_back( copy );
        list += ( i ? ", \"" : "\"" ) + Utf8( values[i] ) + "\"";
    }
    {
        Locked hold( vector );
        copies.swap( vector->items );
    }
    for ( HSTRING item : copies ) WindowsDeleteString( item );   // the old items
    CALL( Self( iface ), 17, " (%u: %s) -> 0", count, list.c_str() );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Iterable_First( void *iface, void **first ) { return Unserved( iface, 6, first ); }

static const void *const VectorVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)Vector_GetAt, (const void *)Vector_get_Size, (const void *)Vector_GetView,
    (const void *)Vector_IndexOf, (const void *)Vector_SetAt, (const void *)Vector_InsertAt,
    (const void *)Vector_RemoveAt, (const void *)Vector_Append, (const void *)Vector_RemoveAtEnd,
    (const void *)Vector_Clear, (const void *)Vector_GetMany, (const void *)Vector_ReplaceAll,
};
static const char *const VectorNames[] =
{
    INSPECTABLE_NAMES, "GetAt", "get_Size", "GetView", "IndexOf", "SetAt", "InsertAt", "RemoveAt", "Append",
    "RemoveAtEnd", "Clear", "GetMany", "ReplaceAll",
};
static const void *const IterableVtbl[] = { INSPECTABLE_SLOTS, (const void *)Iterable_First };
static const char *const IterableNames[] = { INSPECTABLE_NAMES, "First" };

static const InterfaceInfo VectorInfo = INFO( "IVector<String>",
    ( GUID{ 0x98b9acc1, 0x4b56, 0x532e, { 0xac, 0x73, 0x03, 0xd5, 0x29, 0x1c, 0xca, 0x90 } } ), VectorVtbl, VectorNames );
static const InterfaceInfo IterableInfo = INFO( "IIterable<String>",
    ( GUID{ 0xe2fcc7c1, 0x3bfc, 0x5a0b, { 0xb2, 0xb0, 0x72, 0xe7, 0x69, 0xd1, 0xcb, 0x7e } } ), IterableVtbl, IterableNames );

TraceObject *CreateVector( std::string kind )
{
    auto *vector = new TraceVector( kind, L"Windows.Foundation.Collections.IVector`1<String>" );
    vector->Add( &VectorInfo );
    vector->Add( &IterableInfo );
    return vector;
}

std::vector<std::wstring> ReadStrings( IUnknown *vector )
{
    typedef HRESULT (STDMETHODCALLTYPE *Size_t)( void *, UINT32 * );
    typedef HRESULT (STDMETHODCALLTYPE *GetAt_t)( void *, UINT32, HSTRING * );
    std::vector<std::wstring> strings;
    UINT32 size = 0;
    if ( !vector ) return strings;
    void **vtbl = *(void ***)vector;
    if ( FAILED( ( (Size_t)vtbl[7] )( vector, &size ) ) ) return strings;
    for ( UINT32 i = 0; i < size; i++ )
    {
        HSTRING item = nullptr;
        if ( SUCCEEDED( ( (GetAt_t)vtbl[6] )( vector, i, &item ) ) ) strings.push_back( Wide( item ) );
        WindowsDeleteString( item );
    }
    return strings;
}

static std::string ListText( IUnknown *vector )
{
    if ( !vector ) return "null";
    std::string text = "[";
    for ( const std::wstring &item : ReadStrings( vector ) ) text += ( text.size() > 1 ? ", \"" : "\"" ) + Utf8( item ) + "\"";
    return text + "]";
}

// ------------------------------------------------------------
// IMap<HSTRING, IVector<HSTRING>>: FileTypeChoices (the caller's own vectors are kept)
// ------------------------------------------------------------

struct TraceMap : TraceObject
{
    using TraceObject::TraceObject;
    ~TraceMap() override { Drop( entries ); }
    static void Drop( std::vector<std::pair<HSTRING, IUnknown *>> &list )
    {
        for ( auto &entry : list ) { WindowsDeleteString( entry.first ); if ( entry.second ) entry.second->Release(); }
        list.clear();
    }
    std::pair<HSTRING, IUnknown *> *Find( HSTRING key )   // lock held
    {
        for ( auto &entry : entries )
        {
            INT32 order = 1;
            WindowsCompareStringOrdinal( entry.first, key, &order );
            if ( !order ) return &entry;
        }
        return nullptr;
    }
    std::vector<std::pair<HSTRING, IUnknown *>> entries;   // in insertion order
};

static TraceMap *MapOf( void *iface ) { return static_cast<TraceMap *>( Self( iface )->owner ); }

static HRESULT STDMETHODCALLTYPE Map_Lookup( void *iface, HSTRING key, IUnknown **value )
{
    if ( !value ) return E_POINTER;
    TraceMap *map = MapOf( iface );
    bool found;
    {
        Locked hold( map );
        auto *entry = map->Find( key );
        found = entry != nullptr;
        *value = entry ? entry->second : nullptr;
        if ( *value ) ( *value )->AddRef();
    }
    CALL( Self( iface ), 6, " (\"%s\") -> %s", Utf8( key ).c_str(), found ? "found" : "E_BOUNDS" );
    return found ? S_OK : E_BOUNDS;
}

static HRESULT STDMETHODCALLTYPE Map_get_Size( void *iface, UINT32 *size )
{
    if ( !size ) return E_POINTER;
    TraceMap *map = MapOf( iface );
    {
        Locked hold( map );
        *size = (UINT32)map->entries.size();
    }
    CALL( Self( iface ), 7, " -> %u", *size );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Map_HasKey( void *iface, HSTRING key, BOOLEAN *found )
{
    if ( !found ) return E_POINTER;
    TraceMap *map = MapOf( iface );
    {
        Locked hold( map );
        *found = map->Find( key ) != nullptr;
    }
    CALL( Self( iface ), 8, " (\"%s\") -> %d", Utf8( key ).c_str(), *found );
    return S_OK;
}

static HRESULT STDMETHODCALLTYPE Map_GetView( void *iface, void **view ) { return Unserved( iface, 9, view ); }

static HRESULT STDMETHODCALLTYPE Map_Insert( void *iface, HSTRING key, IUnknown *value, BOOLEAN *replaced )
{
    if ( !replaced )
    {
        CALL( Self( iface ), 10, " (\"%s\", no 'replaced' pointer) -> E_POINTER", Utf8( key ).c_str() );
        return E_POINTER;
    }
    TraceMap *map = MapOf( iface );
    std::string values = ListText( value );   // reads the caller's vector, outside our lock
    IUnknown *old = nullptr;
    HSTRING copy = nullptr;
    HRESULT hr = WindowsDuplicateString( key, &copy );
    *replaced = FALSE;
    if ( SUCCEEDED( hr ) )
    {
        if ( value ) value->AddRef();
        Locked hold( map );
        auto *entry = map->Find( key );
        *replaced = entry != nullptr;
        if ( entry ) { old = entry->second; entry->second = value; }
        else { map->entries.emplace_back( copy, value ); copy = nullptr; }
    }
    WindowsDeleteString( copy );
    if ( old ) old->Release();
    CALL( Self( iface ), 10, " (\"%s\", %s) -> %#lx, replaced %d", Utf8( key ).c_str(), values.c_str(), hr, *replaced );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Map_Remove( void *iface, HSTRING key )
{
    TraceMap *map = MapOf( iface );
    std::vector<std::pair<HSTRING, IUnknown *>> removed;
    {
        Locked hold( map );
        auto *entry = map->Find( key );
        if ( entry )
        {
            removed.push_back( *entry );
            map->entries.erase( map->entries.begin() + ( entry - map->entries.data() ) );
        }
    }
    bool found = !removed.empty();
    TraceMap::Drop( removed );
    CALL( Self( iface ), 11, " (\"%s\") -> %s", Utf8( key ).c_str(), found ? "0" : "E_BOUNDS" );
    return found ? S_OK : E_BOUNDS;
}

static HRESULT STDMETHODCALLTYPE Map_Clear( void *iface )
{
    TraceMap *map = MapOf( iface );
    std::vector<std::pair<HSTRING, IUnknown *>> removed;
    {
        Locked hold( map );
        removed.swap( map->entries );
    }
    TraceMap::Drop( removed );
    CALL( Self( iface ), 12, " -> 0" );
    return S_OK;
}

static const void *const MapVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)Map_Lookup, (const void *)Map_get_Size, (const void *)Map_HasKey,
    (const void *)Map_GetView, (const void *)Map_Insert, (const void *)Map_Remove, (const void *)Map_Clear,
};
static const char *const MapNames[] =
{
    INSPECTABLE_NAMES, "Lookup", "get_Size", "HasKey", "GetView", "Insert", "Remove", "Clear",
};

static const InterfaceInfo MapInfo = INFO( "IMap<String, IVector<String>>",
    ( GUID{ 0xe475ca9d, 0x6afb, 0x5992, { 0x99, 0x3e, 0x53, 0xe6, 0xef, 0x7a, 0x9e, 0xcd } } ), MapVtbl, MapNames );
static const InterfaceInfo MapIterableInfo = INFO( "IIterable<IKeyValuePair<String, IVector<String>>>",
    ( GUID{ 0x4fed2669, 0xd0d3, 0x59f6, { 0x91, 0xd9, 0x95, 0x90, 0x2d, 0x72, 0x8d, 0x6a } } ), IterableVtbl, IterableNames );

TraceObject *CreateMap( std::string kind )
{
    auto *map = new TraceMap( kind, L"Windows.Foundation.Collections.IMap`2<String, Windows.Foundation.Collections.IVector`1<String>>" );
    map->Add( &MapInfo );
    map->Add( &MapIterableInfo );
    return map;
}

std::vector<std::pair<std::wstring, std::vector<std::wstring>>> ReadChoices( TraceObject *object )
{
    auto *map = static_cast<TraceMap *>( object );
    std::vector<std::pair<std::wstring, IUnknown *>> held;
    {
        Locked hold( map );
        for ( auto &entry : map->entries )
        {
            if ( entry.second ) entry.second->AddRef();
            held.emplace_back( Wide( entry.first ), entry.second );
        }
    }
    std::vector<std::pair<std::wstring, std::vector<std::wstring>>> choices;
    for ( auto &entry : held )   // the caller's own vectors, read without our lock held
    {
        choices.emplace_back( entry.first, ReadStrings( entry.second ) );
        if ( entry.second ) entry.second->Release();
    }
    return choices;
}

// ------------------------------------------------------------
// Pickers
// ------------------------------------------------------------

Picker::~Picker()
{
    for ( auto &entry : strings ) WindowsDeleteString( entry.second );
    if ( types ) types->Release();
}

std::wstring Picker::String( UINT32 slot )
{
    Locked hold( this );
    auto found = strings.find( slot );
    return found == strings.end() ? L"" : Wide( found->second );
}

HWND Picker::Owner()
{
    UINT64 value;
    {
        Locked hold( this );
        value = window;
    }
    HWND hwnd = (HWND)(UINT_PTR)value;
    return value && IsWindow( hwnd ) ? hwnd : nullptr;
}

static void *CreatePicker( const PickerShape *shape, UINT64 window, const char *how )
{
    auto *picker = new Picker( shape->kind, shape->className );
    picker->Add( shape->picker );
    picker->window = window;
    std::string kind = shape->kind;
    picker->types = shape->choicesMap ? CreateMap( kind + " FileTypeChoices" ) : CreateVector( kind + " FileTypeFilter" );
    LOG( "%s: new picker (%s)", shape->kind, how );
    return picker->Default();
}

// ------------------------------------------------------------
// Factories: IActivationFactory, and the WindowId constructor for the WinAppSDK classes
// ------------------------------------------------------------

struct TraceFactory : TraceObject
{
    TraceFactory( const PickerShape *shape ) : TraceObject( std::string( shape->kind ) + " factory", shape->className ), shape( shape ) {}
    const PickerShape *shape;
};

static const PickerShape *ShapeOf( void *iface ) { return static_cast<TraceFactory *>( Self( iface )->owner )->shape; }

static HRESULT STDMETHODCALLTYPE Factory_ActivateInstance( void *iface, void **instance )
{
    if ( !instance ) return E_POINTER;
    *instance = CreatePicker( ShapeOf( iface ), 0, "ActivateInstance" );
    CALL( Self( iface ), 6, " -> 0" );
    return S_OK;
}

// WindowId is a struct of one UINT64, passed by value; its value is the HWND.
static HRESULT STDMETHODCALLTYPE Factory_CreateInstance( void *iface, UINT64 windowId, void **value )
{
    if ( !value ) return E_POINTER;
    char how[64];
    snprintf( how, sizeof( how ), "CreateInstance, WindowId %#llx", (unsigned long long)windowId );
    *value = CreatePicker( ShapeOf( iface ), windowId, how );
    CALL( Self( iface ), 6, " (WindowId %#llx) -> 0", (unsigned long long)windowId );
    return S_OK;
}

static const void *const ActivationVtbl[] = { INSPECTABLE_SLOTS, (const void *)Factory_ActivateInstance };
static const char *const ActivationNames[] = { INSPECTABLE_NAMES, "ActivateInstance" };
static const void *const WindowIdFactoryVtbl[] = { INSPECTABLE_SLOTS, (const void *)Factory_CreateInstance };
static const char *const WindowIdFactoryNames[] = { INSPECTABLE_NAMES, "CreateInstance" };

static const InterfaceInfo ActivationInfo = INFO( "IActivationFactory",
    ( GUID{ 0x00000035, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } } ), ActivationVtbl, ActivationNames );
static const InterfaceInfo MsOpenFactoryInfo = INFO( "IFileOpenPickerFactory",
    ( GUID{ 0x315e86d7, 0xd7a2, 0x5d81, { 0xb3, 0x79, 0x7a, 0xf7, 0x82, 0x07, 0xb1, 0xaf } } ), WindowIdFactoryVtbl, WindowIdFactoryNames );
static const InterfaceInfo MsSaveFactoryInfo = INFO( "IFileSavePickerFactory (WinAppSDK)",
    ( GUID{ 0x2e256696, 0x30b6, 0x5a05, { 0xa8, 0xf5, 0xc7, 0x52, 0xdb, 0x6d, 0xd2, 0x68 } } ), WindowIdFactoryVtbl, WindowIdFactoryNames );

const PickerShape MsFileOpenPicker = { L"Microsoft.Windows.Storage.Pickers.FileOpenPicker", "MS FileOpenPicker",
                                       &MsOpenInfo, &MsOpenFactoryInfo, false };
const PickerShape MsFileSavePicker = { L"Microsoft.Windows.Storage.Pickers.FileSavePicker", "MS FileSavePicker",
                                       &MsSaveInfo, &MsSaveFactoryInfo, true };

TraceObject *CreateFactory( const PickerShape *shape )
{
    auto *factory = new TraceFactory( shape );
    factory->Add( &ActivationInfo );
    if ( shape->factory ) factory->Add( shape->factory );
    return factory;
}
