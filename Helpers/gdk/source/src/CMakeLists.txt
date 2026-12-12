# ------------------------------------------------------------
# xgameruntime-impl
# ------------------------------------------------------------

add_library(xgameruntime-impl STATIC
        main.cpp
        FullScreenNudge.cpp
        ${IDL_GENERATED_FILES} )

add_dependencies(xgameruntime-impl
        xgameruntime-idl )

# System
target_sources(xgameruntime-impl PRIVATE
        System/XThreading.cpp
        System/XSystem.cpp
        System/XSystemAnalytics.cpp
        System/XGameRuntimeFeature.cpp
        System/XNetworking.cpp
        System/XUser.cpp
        System/XStore.cpp
        System/XGame.cpp
        System/XPackage.cpp
        System/XGameActivation.cpp
        System/XAccessibility.cpp
        System/XError.cpp
        System/XGameEvent.cpp )

# Auth (Xbox Live sign-in building blocks)
set(AUTH_SOURCES
        Auth/AccountStore.cpp
        Auth/GameConfig.cpp
        Auth/ProofKey.cpp
        Auth/RelyingParty.cpp
        Auth/SignInDialog.cpp
        Auth/TokenCache.cpp
        Auth/XblAuth.cpp
        Auth/XblSignature.cpp )

target_sources(xgameruntime-impl PRIVATE
        ${AUTH_SOURCES} )

# System/Threading (based on libHttpClient)
target_sources(xgameruntime-impl PRIVATE
        System/Threading/ThreadPool.cpp
        System/Threading/WaitTimer.cpp
        System/Threading/XAsync.cpp
        System/Threading/XTaskQueue.cpp )

target_link_libraries( xgameruntime-impl PRIVATE
        xgameruntime-common )

target_link_libraries( xgameruntime-impl PUBLIC
        bcrypt
        gdi32
        shell32
        user32
        winhttp )

target_include_directories(xgameruntime-impl
        PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}/include
        ${IDL_BINARY_DIR} )

target_compile_features(xgameruntime-impl
        PUBLIC
        cxx_std_23 )

add_library(xgameruntime SHARED
        xgameruntime.def
        ${IDL_GENERATED_FILES} )

if(WIN32)
    set_target_properties(xgameruntime PROPERTIES
            PREFIX "" )
endif()

target_link_libraries( xgameruntime PUBLIC
        xgameruntime-impl )

set_target_properties(xgameruntime PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
        LINKER_LANGUAGE CXX )



# authtest: offline checks for Auth/, run under Wine (tests/authtest.cpp).
add_executable(authtest
        ${PROJECT_SOURCE_DIR}/tests/authtest.cpp )

# The whole runtime (Auth/ and XUser with its XAsync plumbing), so XUser can be driven offline too.
target_link_libraries(authtest PRIVATE
        xgameruntime-impl
        xgameruntime-common
        bcrypt
        crypt32
        gdi32
        ole32
        shell32
        user32
        winhttp )

target_compile_features(authtest
        PRIVATE
        cxx_std_23 )

set_target_properties(authtest PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin" )

# signintest: the live sign-in chain, run by hand under Wine (tests/signintest.cpp).
add_executable(signintest
        ${PROJECT_SOURCE_DIR}/tests/signintest.cpp
        ${AUTH_SOURCES} )

target_link_libraries(signintest PRIVATE
        xgameruntime-common
        bcrypt
        gdi32
        ole32
        shell32
        user32
        winhttp )

target_compile_features(signintest
        PRIVATE
        cxx_std_23 )

set_target_properties(signintest PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin" )
