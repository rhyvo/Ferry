/*
 * Xbox Game runtime Library
 *
 * Written by Weather.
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

#ifndef __XGAMERUNTIME_PRIVATE_H__
#define __XGAMERUNTIME_PRIVATE_H__

#define COBJMACROS
#include <private/logging.h>
#include <windows.h>
#include <minwindef.h>

#ifdef __cplusplus
// Bug: WinRT in C++ within Wine lacks proper C++ type handling
// Redefine boolean as bool, and DOUBLE as double to prevent compile issues.
// Casting is purely handled by libstdc++, so it's not an issue here.
#undef boolean
#define boolean bool
#undef DOUBLE
#define DOUBLE double

// Bug: __WINESRC__ is not defined in C++ contexts.
#define __WINESRC__ 1
#include <cstdint>
#endif

#define WIDL_EXPLICIT_AGGREGATE_RETURNS

#include <xgameerr.h>
#include <xsystem.h>
#include <xgameruntimeinit.h>
#include <xgameruntimefeature.h>
#include <xnetworking.h>
#include <xuser.h>
#include <xgame.h>
#include <xstore.h>
#include <xpackage.h>
#include <xgameactivation.h>
#include <xaccessibility.h>
#include <xerror.h>
#include <xgameevent.h>
#include <xasync.h>
#include <xasyncprovider.h>
#include <xtaskqueue.h>

#define WIDL_using_Windows_Foundation
#define WIDL_using_Windows_Foundation_Collections
#include "windows.foundation.h"
#define WIDL_using_Windows_Globalization
#include "windows.globalization.h"
#define WIDL_using_Windows_System_Profile
#include "windows.system.profile.h"

#define E_ILLEGAL_METHOD_CALL                              _HRESULT_TYPEDEF_(0x8000000E)

extern IXThreadingImpl *x_threading_impl;
extern IXSystemImpl5 *x_system;
extern IXSystemAnalyticsImpl *x_system_analytics;
extern IXGameRuntimeFeatureImpl *x_game_runtime_feature;
extern IXNetworkingImpl2 *x_networking;
extern IXUserImpl6 *x_user;
extern IXUserDeviceImpl2 *x_user_device;
extern IXStoreImpl6 *x_store;
extern IXGameImpl3 *x_game;
extern IXPackageImpl4 *x_package;
extern IXGameActivationImpl *x_game_activation;
extern IXAccessibilityImpl2 *x_accessibility;
extern IXErrorImpl *x_error;
extern IXGameEventImpl *x_game_event;

#endif
