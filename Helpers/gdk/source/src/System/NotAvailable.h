/*
 * Xbox Game runtime Library
 *  Shared helper for the components that have no service behind them.
 *
 * The async-failure pattern is this port's own, derived from System/XStore.cpp. Ported by Rhyvo, MIT/LGPL-2.1.
 *
 * An async call must not fail in the call itself: the title waits for a completion callback and hangs without one.
 * FailAsync finishes the operation asynchronously (XAsyncBegin, Schedule, Complete) with E_NOTIMPL.
 */

#ifndef __XGAMERUNTIME_NOT_AVAILABLE_H__
#define __XGAMERUNTIME_NOT_AVAILABLE_H__

#include "../private.h"

inline HRESULT CALLBACK NotAvailableProvider( XAsyncOp op, const XAsyncProviderData *data )
{
    switch ( op )
    {
    case XAsyncOp::Begin:
        return XAsyncSchedule( data->async, 0 );
    case XAsyncOp::DoWork:
        XAsyncComplete( data->async, E_NOTIMPL, 0 );
        return S_OK;
    default:
        return S_OK;
    }
}

inline HRESULT FailAsync( XAsyncBlock *async, const void *identity, const char *name )
{
    return XAsyncBegin( async, nullptr, identity, name, NotAvailableProvider );
}

#endif
