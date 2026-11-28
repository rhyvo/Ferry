/*
 * gdkpickers: the agile IAsyncOperation<T> + IAsyncInfo a pick returns, and the PickFileResult it ends with.
 *
 * The IAsyncOperation<PickFileResult> pattern and IPickFileResult are ported from BedrockOnLinux patch 0001,
 * Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see LICENSES/BedrockOnLinux-MIT.txt). The
 * PickFileResult IID and class name match the game's own Microsoft.WindowsAppRuntime.dll (its GetIids and
 * GetRuntimeClassName).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "AsyncOp.h"

#include <objbase.h>

static const char *const StatusNames[] = { "Started", "Completed", "Canceled", "Error" };

// ------------------------------------------------------------
// IPickFileResult: 6 get_Path
// ------------------------------------------------------------

struct PickFileResult : TraceObject
{
    PickFileResult( const std::wstring &path )
        : TraceObject( "PickFileResult", L"Microsoft.Windows.Storage.Pickers.PickFileResult" ), path( path ) {}
    std::wstring path;   // never changes
};

static HRESULT STDMETHODCALLTYPE Result_get_Path( void *iface, HSTRING *value )
{
    if ( !value ) return E_POINTER;
    const std::wstring &path = static_cast<PickFileResult *>( Self( iface )->owner )->path;
    HRESULT hr = WindowsCreateString( path.c_str(), (UINT32)path.size(), value );
    CALL( Self( iface ), 6, " -> \"%s\" %#lx", Utf8( path ).c_str(), hr );
    return hr;
}

static const void *const ResultVtbl[] = { INSPECTABLE_SLOTS, (const void *)Result_get_Path };
static const char *const ResultNames[] = { INSPECTABLE_NAMES, "get_Path" };
static const InterfaceInfo ResultInfo = INFO( "IPickFileResult",
    ( GUID{ 0xe6f2e3d6, 0x7bb0, 0x5d81, { 0x9e, 0x7d, 0x6f, 0xd3, 0x5a, 0x1f, 0x25, 0xab } } ), ResultVtbl, ResultNames );

TraceObject *CreatePickFileResult( const std::wstring &path )
{
    auto *result = new PickFileResult( path );
    result->Add( &ResultInfo );
    return result;
}

// ------------------------------------------------------------
// The operation
// ------------------------------------------------------------

AsyncOp::AsyncOp( std::string kind ) : TraceObject( std::move( kind ), L"Windows.Foundation.IAsyncOperation`1" )
{
    static LONG next = 0;
    id = (UINT32)InterlockedIncrement( &next );
}

static const UINT DeliverMessage = WM_USER + 1;

AsyncOp::~AsyncOp()
{
    if ( window ) PostMessageW( window, DeliverMessage, 0, 0 );   // never ended: only take the window down
    if ( handler ) handler->Release();
    if ( result ) result->Release();
}

static AsyncOp *AsyncOf( void *iface ) { return static_cast<AsyncOp *>( Self( iface )->owner ); }

// AsyncOperationCompletedHandler<T>: 3 Invoke(operation, status). Called without the lock held.
static void Invoke( AsyncOp *op, IUnknown *handler, INT32 status )
{
    typedef HRESULT (STDMETHODCALLTYPE *Invoke_t)( void *, void *, INT32 );
    HRESULT hr = ( (Invoke_t)( *(void ***)handler )[3] )( handler, op->Default(), status );
    LOG( "%s %u: Completed handler Invoke(%s) -> %#lx", op->kind.c_str(), op->id, StatusNames[status], hr );
    handler->Release();
}

// ------------------------------------------------------------
// Delivery in the caller's apartment
// ------------------------------------------------------------

struct Posted
{
    AsyncOp *op;            // one reference
    IUnknown *handler;      // one reference, or null when the window only has to go
    INT32 status;
};

// Runs on the STA caller's thread, from its own message loop.
static LRESULT CALLBACK CompletionProc( HWND window, UINT message, WPARAM wparam, LPARAM lparam )
{
    if ( message != DeliverMessage ) return DefWindowProcW( window, message, wparam, lparam );
    auto *posted = reinterpret_cast<Posted *>( lparam );
    if ( posted )
    {
        LOG( "%s %u: delivered on the caller's STA thread%s", posted->op->kind.c_str(), posted->op->id,
             posted->handler ? ", calling its handler" : ", no handler yet" );
        if ( posted->handler ) Invoke( posted->op, posted->handler, posted->status );
        posted->op->Release();
        delete posted;
    }
    DestroyWindow( window );
    return 0;
}

static HWND CreateCompletionWindow()
{
    static HMODULE module = [] {
        HMODULE found = nullptr;
        GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            reinterpret_cast<LPCWSTR>( &CompletionProc ), &found );
        return found;
    }();
    static ATOM atom = [] {
        WNDCLASSW type = {};
        type.lpfnWndProc = CompletionProc;
        type.hInstance = module;
        type.lpszClassName = L"GdkPickersCompletion";
        return RegisterClassW( &type );
    }();
    if ( !atom ) return nullptr;
    return CreateWindowExW( 0, L"GdkPickersCompletion", nullptr, 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, module, nullptr );
}

static const char *const ApartmentNames[] = { "no apartment (no COM)", "an STA", "the MTA" };

static void CaptureCaller( AsyncOp *op )
{
    APTTYPE type = APTTYPE_CURRENT;
    APTTYPEQUALIFIER qualifier = APTTYPEQUALIFIER_NONE;
    HRESULT hr = CoGetApartmentType( &type, &qualifier );
    op->callerThread = GetCurrentThreadId();
    if ( FAILED( hr ) ) op->apartment = Apartment::None;
    else if ( type == APTTYPE_STA || type == APTTYPE_MAINSTA ) op->apartment = Apartment::Sta;
    else op->apartment = Apartment::Mta;   // the MTA, the implicit MTA, or the neutral apartment
    if ( op->apartment == Apartment::Sta ) op->window = CreateCompletionWindow();
    LOG( "%s %u: caller thread %lu is in %s%s%s", op->kind.c_str(), op->id, op->callerThread,
         ApartmentNames[(int)op->apartment], qualifier == APTTYPEQUALIFIER_IMPLICIT_MTA ? " (implicit)" : "",
         op->apartment == Apartment::Sta && !op->window ? "; no completion window, the handler runs where the pick ends" : "" );
}

// Runs the handler (if any) in the caller's apartment. `ending`: the operation has just ended, so the STA completion
// window goes too.
static void Deliver( AsyncOp *op, IUnknown *handler, INT32 status, bool ending )
{
    HWND window = nullptr;
    if ( ending )
    {
        Locked hold( op );
        std::swap( window, op->window );
    }
    switch ( op->apartment )
    {
    case Apartment::Sta:
        if ( GetCurrentThreadId() == op->callerThread )
        {
            if ( handler ) LOG( "%s %u: on the caller's STA thread already, calling its handler", op->kind.c_str(), op->id );
            if ( handler ) Invoke( op, handler, status );
            if ( window ) DestroyWindow( window );
            return;
        }
        if ( window )
        {
            auto *posted = new Posted{ op, handler, status };
            op->AddRef();
            if ( PostMessageW( window, DeliverMessage, 0, reinterpret_cast<LPARAM>( posted ) ) )
            {
                LOG( "%s %u: posted to the caller's STA thread %lu", op->kind.c_str(), op->id, op->callerThread );
                return;
            }
            LOG( "%s %u: could not post to the caller's STA thread (%lu); calling here", op->kind.c_str(), op->id, GetLastError() );
            op->Release();
            delete posted;
        }
        else if ( handler ) LOG( "%s %u: no completion window on the caller's STA thread; calling here", op->kind.c_str(), op->id );
        if ( handler ) Invoke( op, handler, status );
        return;
    case Apartment::Mta:
        if ( handler )
        {
            HRESULT com = CoInitializeEx( nullptr, COINIT_MULTITHREADED );
            LOG( "%s %u: calling its handler in the MTA (CoInitializeEx %#lx)", op->kind.c_str(), op->id, com );
            Invoke( op, handler, status );
            if ( SUCCEEDED( com ) ) CoUninitialize();
        }
        return;
    case Apartment::None:
        if ( handler ) LOG( "%s %u: the caller had no COM; calling its handler here", op->kind.c_str(), op->id );
        if ( handler ) Invoke( op, handler, status );
        return;
    }
}

// The handler to call now that the operation has ended, if it is set and has not run (lock held).
static IUnknown *TakeHandler( AsyncOp *op )
{
    if ( !op->handler || op->invoked ) return nullptr;
    op->invoked = true;
    op->handler->AddRef();
    return op->handler;
}

bool AsyncOp::IsStarted()
{
    Locked hold( this );
    return status == Started && !closed;
}

bool AsyncOp::Complete( HRESULT hr, TraceObject *value )
{
    IUnknown *call;
    INT32 ended;
    {
        Locked hold( this );
        if ( status != Started || closed )
        {
            LOG( "%s %u: already %s; result %#lx dropped", kind.c_str(), id, StatusNames[status], hr );
            return false;
        }
        status = ended = SUCCEEDED( hr ) ? Completed : Error;
        error = SUCCEEDED( hr ) ? S_OK : hr;
        if ( ( result = SUCCEEDED( hr ) ? value : nullptr ) ) result->AddRef();
        call = TakeHandler( this );
    }
    LOG( "%s %u done: %s, ErrorCode %#lx, %s; %s", kind.c_str(), id, StatusNames[ended], error,
         result ? "a result" : "no result", call ? "calling its handler" : "no handler yet" );
    Deliver( this, call, ended, true );
    return true;
}

static HRESULT STDMETHODCALLTYPE Operation_put_Completed( void *iface, IUnknown *handler )
{
    AsyncOp *op = AsyncOf( iface );
    IUnknown *call = nullptr;
    HRESULT hr = S_OK;
    INT32 status;
    {
        Locked hold( op );
        status = op->status;
        if ( op->closed ) hr = E_ILLEGAL_METHOD_CALL;
        else if ( op->handlerSet ) hr = E_ILLEGAL_DELEGATE_ASSIGNMENT;
        else
        {
            op->handlerSet = true;
            if ( ( op->handler = handler ) ) handler->AddRef();
            if ( status != Started ) call = TakeHandler( op );
        }
    }
    CALL( Self( iface ), 6, " (%p) -> %#lx%s", (void *)handler, hr,
          FAILED( hr ) ? "" : status == Started ? "; called when the pick ends" : "; already ended, calling it now" );
    if ( call ) Deliver( op, call, status, false );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Operation_get_Completed( void *iface, IUnknown **handler )
{
    if ( !handler ) return E_POINTER;
    AsyncOp *op = AsyncOf( iface );
    HRESULT hr = S_OK;
    {
        Locked hold( op );
        *handler = op->closed ? nullptr : op->handler;
        if ( op->closed ) hr = E_ILLEGAL_METHOD_CALL;
        else if ( *handler ) ( *handler )->AddRef();
    }
    CALL( Self( iface ), 7, " -> %p %#lx", (void *)*handler, hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Operation_GetResults( void *iface, void **results )
{
    if ( !results ) return E_POINTER;
    AsyncOp *op = AsyncOf( iface );
    HRESULT hr;
    INT32 status;
    *results = nullptr;
    {
        Locked hold( op );
        status = op->status;
        if ( op->closed || status == Started ) hr = E_ILLEGAL_METHOD_CALL;
        else if ( status == Canceled ) hr = E_ABORT;
        else if ( status == Error ) hr = op->error;
        else
        {
            hr = S_OK;
            if ( op->result ) { op->result->AddRef(); *results = op->result->Default(); }
        }
    }
    CALL( Self( iface ), 8, " (%s%s) -> %#lx, %s", op->closed ? "closed, " : "", StatusNames[status], hr,
          *results ? "a PickFileResult" : "no result" );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Info_get_Id( void *iface, UINT32 *id )
{
    if ( !id ) return E_POINTER;
    AsyncOp *op = AsyncOf( iface );
    Locked hold( op );
    *id = op->id;
    return op->closed ? E_ILLEGAL_METHOD_CALL : S_OK;
}

static HRESULT STDMETHODCALLTYPE Info_get_Status( void *iface, INT32 *status )
{
    if ( !status ) return E_POINTER;
    AsyncOp *op = AsyncOf( iface );
    HRESULT hr;
    {
        Locked hold( op );
        *status = op->status;
        hr = op->closed ? E_ILLEGAL_METHOD_CALL : S_OK;
    }
    CALL( Self( iface ), 7, " -> %s %#lx", StatusNames[*status], hr );
    return hr;
}

static HRESULT STDMETHODCALLTYPE Info_get_ErrorCode( void *iface, HRESULT *error )
{
    if ( !error ) return E_POINTER;
    AsyncOp *op = AsyncOf( iface );
    HRESULT hr;
    {
        Locked hold( op );
        hr = op->closed ? E_ILLEGAL_METHOD_CALL : S_OK;
        *error = op->closed ? E_ILLEGAL_METHOD_CALL : op->error;
    }
    CALL( Self( iface ), 8, " -> %#lx", *error );
    return hr;
}

// Cancel ends a Started operation as Canceled and calls its handler; the dialog stays up until the player closes it,
// and what it returns is dropped.
static HRESULT STDMETHODCALLTYPE Info_Cancel( void *iface )
{
    AsyncOp *op = AsyncOf( iface );
    IUnknown *call = nullptr;
    HRESULT hr = S_OK;
    INT32 status;
    bool ended = false;
    {
        Locked hold( op );
        if ( op->closed ) hr = E_ILLEGAL_METHOD_CALL;
        else if ( op->status == Started )
        {
            op->status = Canceled;
            call = TakeHandler( op );
            ended = true;
        }
        status = op->status;
    }
    CALL( Self( iface ), 9, " -> %#lx (status %s)", hr, StatusNames[status] );
    if ( ended ) Deliver( op, call, Canceled, true );
    return hr;
}

// Close: refused while Started; afterwards status, ErrorCode, results and the handler are gone.
static HRESULT STDMETHODCALLTYPE Info_Close( void *iface )
{
    AsyncOp *op = AsyncOf( iface );
    IUnknown *handler = nullptr;
    TraceObject *result = nullptr;
    HRESULT hr = S_OK;
    {
        Locked hold( op );
        if ( op->status == Started && !op->closed ) hr = E_ILLEGAL_STATE_CHANGE;
        else if ( !op->closed )
        {
            op->closed = true;
            std::swap( handler, op->handler );
            std::swap( result, op->result );
        }
    }
    CALL( Self( iface ), 10, " -> %#lx", hr );
    if ( handler ) handler->Release();
    if ( result ) result->Release();
    return hr;
}

static const void *const OperationVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)Operation_put_Completed, (const void *)Operation_get_Completed,
    (const void *)Operation_GetResults,
};
static const char *const OperationNames[] = { INSPECTABLE_NAMES, "put_Completed", "get_Completed", "GetResults" };
static const void *const InfoVtbl[] =
{
    INSPECTABLE_SLOTS, (const void *)Info_get_Id, (const void *)Info_get_Status, (const void *)Info_get_ErrorCode,
    (const void *)Info_Cancel, (const void *)Info_Close,
};
static const char *const InfoNames[] = { INSPECTABLE_NAMES, "get_Id", "get_Status", "get_ErrorCode", "Cancel", "Close" };

static const InterfaceInfo AsyncInfoInfo = INFO( "IAsyncInfo",
    ( GUID{ 0x00000036, 0x0000, 0x0000, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } } ), InfoVtbl, InfoNames );
// The three results: IIDs as widl and the WinRT pinterface rule compute them (they match patch 0001/0010 and the
// values in the game's Microsoft.WindowsAppRuntime.dll).
const InterfaceInfo PickFileOperation = INFO( "IAsyncOperation<PickFileResult>",
    ( GUID{ 0x98316bd9, 0x5a80, 0x5c8a, { 0x8f, 0x99, 0x2e, 0xfb, 0xe1, 0xe7, 0x02, 0x33 } } ), OperationVtbl, OperationNames );
const InterfaceInfo PickFilesOperation = INFO( "IAsyncOperation<IVectorView<PickFileResult>>",
    ( GUID{ 0xf8cde12a, 0x675a, 0x5291, { 0xb0, 0x48, 0x58, 0x6c, 0x26, 0x25, 0xae, 0x3e } } ), OperationVtbl, OperationNames );

AsyncOp *CreateAsyncOp( std::string kind, const InterfaceInfo *operation )
{
    auto *op = new AsyncOp( std::move( kind ) );
    op->Add( operation );
    op->Add( &AsyncInfoInfo );
    CaptureCaller( op );
    return op;
}

// ------------------------------------------------------------
// Picks this DLL does not serve (PickMultipleFilesAsync)
// ------------------------------------------------------------

static DWORD WINAPI FailLater( void *param )
{
    auto *op = static_cast<AsyncOp *>( param );
    Sleep( 100 );   // as a dialog would, so the caller's put_Completed normally comes first
    op->Complete( E_NOTIMPL, nullptr );
    op->Release();
    return 0;
}

HRESULT StartUnservedPick( void *iface, UINT32 slot, const InterfaceInfo *operation, void **out )
{
    if ( !out ) return E_POINTER;
    AsyncOp *op = CreateAsyncOp( Self( iface )->owner->kind + " " + SlotName( Self( iface ), slot ), operation );
    *out = op->Default();
    CALL( Self( iface ), slot, " -> %s %u (not served: fails with E_NOTIMPL from a worker)", operation->name, op->id );
    op->AddRef();
    HANDLE worker = CreateThread( nullptr, 0, FailLater, op, 0, nullptr );
    if ( worker ) CloseHandle( worker );
    else FailLater( op );
    return S_OK;
}
