/*
 * gdkpickers: the agile IAsyncOperation<T> + IAsyncInfo a pick returns, and the PickFileResult it ends with.
 *
 * The IAsyncOperation<PickFileResult> pattern and IPickFileResult are ported from BedrockOnLinux patch 0001,
 * Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#ifndef GDKPICKERS_ASYNCOP_H
#define GDKPICKERS_ASYNCOP_H

#include "Trace.h"

enum : INT32 { Started = 0, Completed = 1, Canceled = 2, Error = 3 };

// The caller's apartment when the pick started. C++/WinRT's co_await resumes inline only when the handler runs in the
// context it captured; otherwise it calls IContextCallback::ContextCallback, which this Wine's combase cannot do.
enum class Apartment { None, Sta, Mta };

// Starts Started. Whoever ends it (Complete or the caller's Cancel) calls the Completed handler once, if one is set;
// otherwise put_Completed calls it right away. Close is allowed once it has ended and drops the handler and result.
// The handler runs in the caller's apartment: an STA caller gets it on its own thread, through a message-only window
// made there when the pick started; for an MTA caller the thread that runs it joins the MTA first.
struct AsyncOp : TraceObject
{
    explicit AsyncOp( std::string kind );
    ~AsyncOp() override;

    // Completed with `result` (may be null: a dismissed dialog) when hr succeeds, Error with hr otherwise. False
    // when the operation had already ended (the caller canceled it), and then nothing changes.
    bool Complete( HRESULT hr, TraceObject *result );
    bool IsStarted();

    UINT32 id;
    INT32 status = Started;
    HRESULT error = S_OK;
    bool closed = false;
    TraceObject *result = nullptr;          // one reference
    IUnknown *handler = nullptr;            // one reference, kept for get_Completed until Close
    bool handlerSet = false, invoked = false;
    Apartment apartment = Apartment::None;
    DWORD callerThread = 0;
    HWND window = nullptr;                  // STA: the completion window on the caller's thread, until the op ends
};

extern const InterfaceInfo PickFileOperation, PickFilesOperation;

// A new operation of that type (one reference), Started, with the calling thread's apartment recorded. Call it on the
// thread that called Pick*Async.
AsyncOp *CreateAsyncOp( std::string kind, const InterfaceInfo *operation );

// Microsoft.Windows.Storage.Pickers.PickFileResult for a path (one reference).
TraceObject *CreatePickFileResult( const std::wstring &path );

// A pick this DLL does not serve: an operation that fails with E_NOTIMPL from a worker thread a moment later.
HRESULT StartUnservedPick( void *iface, UINT32 slot, const InterfaceInfo *operation, void **out );

#endif
