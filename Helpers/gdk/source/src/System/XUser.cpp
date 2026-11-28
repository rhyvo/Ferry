/*
 * Xbox Game runtime Library
 *  GDK Component: System API -> XUser
 *
 * Interface layout from WineGDK dlls/xgameruntime/GDKComponent/System/XUser.cpp. One Xbox user, signed in with the
 * Auth/ module (Microsoft account device code, then the Xbox token chain); token results laid out as
 * BedrockOnLinux's winegdk-native5 XUser.c (patch 0001) lays them out.
 *
 *  - XUserAddAsync with AddDefaultUserSilently signs the saved account in (refresh, then the token chain). No saved
 *    account, or any failure: E_GAMEUSER_NO_DEFAULT_USER, as Windows answers when nobody is signed in.
 *  - XUserAddAsync without it, and XUserAddByIdWithUiAsync, open the sign-in window; closing it gives E_ABORT, as
 *    Windows gives when the player dismisses its sign-in UI.
 *  - Sign-ins and token requests run on a thread-pool thread (they block on HTTPS or on the window), never on the
 *    game's thread; the async block's callback then runs on its own queue.
 *  - Signed out, every call that takes a user handle fails with E_GAMEUSER_USER_NOT_FOUND, as the offline XUser did.
 *
 * Portions ported from BedrockOnLinux, Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 * Portions derived from WineGDK (LGPL-2.1-or-later), written by Weather; see LICENSES/LGPL-2.1.txt.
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

#include "../private.h"

#include "../Auth/AccountStore.h"
#include "../Auth/GameConfig.h"
#include "../Auth/ProofKey.h"
#include "../Auth/RelyingParty.h"
#include "../Auth/SignInDialog.h"
#include "../Auth/XblAuth.h"

#include <atomic>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// Call log: one INFO line per call with the method name, its vtable slot (counted from the start of the
// interface, IUnknown being slots 0-2, so the first method is 3), the key arguments and the HRESULT.
// The first kLogFirst calls of each method are logged; after that only a count line at 100, 1000, 10000...
// Never log token values, header values or bodies: only the option flags, the method and URL host+path.
static constexpr int kLogFirst = 20;
static std::atomic<int> s_callCount[3][64];

static std::string UrlHostPath( const char *url )
{
    if ( !url ) return "(null)";
    std::string s( url );
    s.erase( s.find_first_of( "?#" ) == std::string::npos ? s.size() : s.find_first_of( "?#" ) );
    size_t scheme = s.find( "://" );
    return scheme == std::string::npos ? s : s.substr( scheme + 3 );
}

static std::string UrlHostPath( const WCHAR *url )
{
    if ( !url ) return "(null)";
    std::string a;
    for ( ; *url; ++url ) a += *url < 128 ? (char)*url : '?';
    return UrlHostPath( a.c_str() );
}

struct XCall
{
    const char *iface, *name;
    int slot, idx, n;
    char text[256];

    XCall( const char *iface, int slot, const char *name ) : iface( iface ), name( name ), slot( slot )
    {
        idx = !strcmp( iface, "IXUserImpl6" ) ? 0 : !strcmp( iface, "IXUserDeviceImpl2" ) ? 1 : 2;
        n = ++s_callCount[idx][slot];
        text[0] = 0;
    }

    void args( const char *fmt, ... ) __attribute__(( format( printf, 2, 3 ) ))
    {
        va_list va;
        va_start( va, fmt );
        vsnprintf( text, sizeof( text ), fmt, va );
        va_end( va );
        // drop the trailing newline some of the original messages carry
        for ( size_t l = strlen( text ); l && ( text[l - 1] == '\n' || text[l - 1] == ' ' ); ) text[--l] = 0;
    }

    template <class T> T done( T result )
    {
        if ( n <= kLogFirst )
            INFO( "%s slot %d %s #%d (%s) -> %#lx\n", iface, slot, name, n, text, (unsigned long)(ULONG)(LONG_PTR)result );
        else if ( n == 100 || n == 1000 || n == 10000 || n == 100000 )
            INFO( "%s slot %d %s: %d calls so far (only the first %d logged)\n", iface, slot, name, n, kLogFirst );
        return result;
    }
};

static std::atomic<UINT64> s_userToken{ 1 };

static const char s_userAddIdentity = 0;
static const char s_userAddByIdIdentity = 0;
static const char s_tokenIdentity = 0;
static const char s_tokenUtf16Identity = 0;

static void NewToken( XTaskQueueRegistrationToken *token )
{
    if ( token ) token->token = s_userToken++;
}

// ---- The signed-in user ----

// Everything one sign-in needs. Shared: a token request still running keeps it alive after a sign-out.
struct Account
{
    AccountStore store; // %LOCALAPPDATA%\XboxRuntime\ .
    ProofKey key;
    XblSession session;

    explicit Account( const GameConfig &config ) : session( config, key, store ) {}
};

// The one user handle this runtime hands out; its local id never changes.
static char s_userObject;
static const XUserHandle s_user = reinterpret_cast<XUserHandle>( &s_userObject );
static constexpr UINT64 s_localId = 1;

static std::mutex s_lock;                  // the four below; never held while calling into the game or the network
static std::shared_ptr<Account> s_account; // the signed-in account, null while signed out
static CachedToken s_identity{};           // the last signed-in user (xuid, gamertag); kept after a sign-out
static bool s_everSignedIn = false;        // a later sign-in is "SignedInAgain"
struct ChangeRegistration
{
    UINT64 token;
    XTaskQueueHandle queue; // ours (duplicated), may be null
    void *context;
    XUserChangeEventCallback *callback;
};
static std::vector<ChangeRegistration> s_changeRegistrations;

static std::mutex s_signInLock;               // one sign-in at a time (held throughout, window included)
static std::atomic<int> s_windowsShown{ 0 };  // sign-in windows that have closed
static uint64_t s_silentFailedAt = 0;         // a silent sign-in that reached Microsoft failed then (FILETIME); s_signInLock
static std::atomic<bool> s_savedRefused{ false }; // Microsoft refused the saved account: no silent sign-in until a new one
static constexpr uint64_t SilentRetryAfter = 60ULL * 10000000ULL;

static std::shared_ptr<Account> SignedInAccount( XUserHandle user )
{
    std::lock_guard guard( s_lock );
    return user == s_user ? s_account : nullptr;
}

// The identity of user, if it is ours and has signed in (a signed-out handle keeps its xuid and gamertag).
static bool KnownUser( XUserHandle user, CachedToken *identity = nullptr )
{
    std::lock_guard guard( s_lock );
    if ( user != s_user || s_identity.xuid.empty() ) return false;
    if ( identity ) *identity = s_identity;
    return true;
}

struct ChangeNotice
{
    XUserChangeEventCallback *callback;
    void *context;
    XUserChangeEvent event;
};

static void WINAPI DeliverChange( void *context, BOOLEAN canceled )
{
    auto *notice = static_cast<ChangeNotice *>( context );
    if ( !canceled ) notice->callback( notice->context, XUserLocalId{ s_localId }, notice->event );
    delete notice;
}

// Every registered callback, each on the queue it was registered with.
static void FireChangeEvent( XUserChangeEvent event )
{
    std::vector<std::pair<XTaskQueueHandle, ChangeNotice *>> targets;
    {
        std::lock_guard guard( s_lock );
        for ( auto &r : s_changeRegistrations )
        {
            XTaskQueueHandle queue = nullptr;
            if ( r.queue && FAILED( XTaskQueueDuplicateHandle( r.queue, &queue ) ) ) queue = nullptr;
            targets.emplace_back( queue, new ChangeNotice{ r.callback, r.context, event } );
        }
    }
    INFO( "user change event %u to %zu callback(s)\n", (UINT32)event, targets.size() );
    for ( auto [queue, notice] : targets )
    {
        // Only ever on the registered queue: never the game's callback inline on one of our threads.
        HRESULT hr = queue ? XTaskQueueSubmitCallback( queue, XTaskQueuePort::Completion, notice, DeliverChange ) : E_FAIL;
        if ( queue ) XTaskQueueCloseHandle( queue );
        if ( FAILED( hr ) )
        {
            WARN( "user change event %u dropped for one callback: its queue is gone (%#lx)\n", (UINT32)event, hr );
            delete notice;
        }
    }
}

// Microsoft refused the saved sign-in while account was signed in.
static void SignOut( const std::shared_ptr<Account> &account )
{
    {
        std::lock_guard guard( s_lock );
        if ( s_account != account ) return;
        s_account.reset();
    }
    s_savedRefused = true;
    WARN( "Microsoft no longer accepts the saved sign-in; signed out\n" );
    FireChangeEvent( XUserChangeEvent::SignedOut );
}

// The saved account, refreshed and signed in to Xbox. refused: Microsoft said no to the saved refresh token.
static HRESULT SilentSignIn( std::shared_ptr<Account> &out, bool &refused )
{
    auto account = std::make_shared<Account>( LoadGameConfigBesideExe() );
    SavedAccount saved;
    refused = false;
    HRESULT hr = account->store.Load( saved );
    if ( FAILED( hr ) ) return hr; // nobody saved (or the file is unreadable)

    std::wstring keyPath = saved.proofKeyPath.empty() ? account->store.Dir() + L"proofkey.bin" : saved.proofKeyPath;
    if ( FAILED( ProofKey::Load( keyPath, account->key ) ) )
    {
        WARN( "the saved device key is missing or unreadable; making a new one\n" );
        hr = ProofKey::Create( account->key );
        if ( SUCCEEDED( hr ) && FAILED( account->key.Save( keyPath ) ) ) WARN( "could not save the new device key\n" );
        if ( FAILED( hr ) ) return hr;
    }

    std::string accessToken;
    hr = MsaRefresh( saved.msaRefreshToken, accessToken );
    if ( FAILED( hr ) )
    {
        refused = hr == E_ACCESSDENIED || hr == E_ABORT; // an OAuth error answer, e.g. invalid_grant
        return hr;
    }
    if ( FAILED( account->store.Save( saved ) ) ) WARN( "could not save the refreshed sign-in\n" ); // Microsoft rotates it
    hr = account->session.SignInWithMsaAccessToken( accessToken );
    if ( SUCCEEDED( hr ) ) out = account;
    return hr;
}

// Signs the user in: silently from the saved account, or through the sign-in window. Blocks (HTTPS, the window).
// cancel (UI only, may be null): set when the game cancels its call. signedInAgain: the caller fires SignedInAgain,
// once no lock is held.
static HRESULT AddUser( bool silent, HANDLE cancel, bool &signedInAgain )
{
    signedInAgain = false;
    int shown = s_windowsShown;
    std::lock_guard signIn( s_signInLock );
    if ( SignedInAccount( s_user ) ) return S_OK;

    std::shared_ptr<Account> account;
    HRESULT hr;
    if ( silent )
    {
        // Never retried in a loop: a refused account waits for a new sign-in, any other failure 60 s.
        uint64_t now = FiletimeNow();
        if ( s_savedRefused || ( s_silentFailedAt && now < s_silentFailedAt + SilentRetryAfter ) ) return E_GAMEUSER_NO_DEFAULT_USER;
        bool refused = false;
        hr = SilentSignIn( account, refused );
        if ( FAILED( hr ) && hr != E_GAMEUSER_NO_DEFAULT_USER )
        {
            s_silentFailedAt = now;
            if ( refused ) s_savedRefused = true;
            WARN( "silent sign-in failed (%#lx%s); signed out\n", hr, refused ? ", Microsoft refused the saved account" : "" );
        }
        if ( FAILED( hr ) ) return E_GAMEUSER_NO_DEFAULT_USER;
    }
    else
    {
        if ( s_windowsShown != shown ) return E_ABORT; // a window closed while this request waited: the player said no
        if ( cancel && WaitForSingleObject( cancel, 0 ) == WAIT_OBJECT_0 ) return E_ABORT; // cancelled while waiting
        account = std::make_shared<Account>( LoadGameConfigBesideExe() );
        std::wstring keyPath = account->store.Dir() + L"proofkey.bin";
        hr = SUCCEEDED( ProofKey::Load( keyPath, account->key ) ) ? S_OK : ProofKey::Create( account->key );
        if ( SUCCEEDED( hr ) ) hr = RunSignInDialog( account->session, nullptr, cancel );
        ++s_windowsShown;
        if ( FAILED( hr ) ) return E_ABORT;
        s_savedRefused = false, s_silentFailedAt = 0;
    }

    CachedToken identity = account->session.Identity();
    if ( identity.xuid.empty() ) // never a user that didn't really sign in
    {
        WARN( "sign-in finished without an Xbox user id; signed out\n" );
        return silent ? E_GAMEUSER_NO_DEFAULT_USER : E_ABORT;
    }
    {
        std::lock_guard guard( s_lock );
        s_account = account;
        s_identity = identity;
        signedInAgain = s_everSignedIn;
        s_everSignedIn = true;
    }
    INFO( "user signed in %s\n", silent ? "silently" : "through the sign-in window" );
    return S_OK;
}

// ---- Async work ----

// Work that blocks (HTTPS, the sign-in window). It runs on a thread-pool thread, never the caller's (a game thread)
// nor its queue's; completing the block then runs the game's callback on that queue.
struct Job
{
    std::function<HRESULT( Job & )> work;
    XAsyncBlock *async = nullptr; // the provider's block
    HANDLE cancel = nullptr;      // UI adds: set by XAsyncCancel, closes the sign-in window
    enum { User, Token, TokenUtf16 } kind = User;
    std::string token, signature;       // Token
    std::wstring tokenW, signatureW;    // TokenUtf16

    ~Job()
    {
        if ( cancel ) CloseHandle( cancel );
    }

    SIZE_T ResultSize() const
    {
        switch ( kind )
        {
        case User: return sizeof( XUserHandle );
        case Token: return sizeof( XUserGetTokenAndSignatureData ) + token.size() + 1 + signature.size() + 1;
        default: return sizeof( XUserGetTokenAndSignatureUtf16Data ) + ( tokenW.size() + 1 + signatureW.size() + 1 ) * sizeof( WCHAR );
        }
    }

    // As native5's XUserGetTokenAndSignatureProvider GetResult: the strings follow the struct, sizes count the NUL
    // (and are in bytes for UTF-16).
    void Fill( void *buffer ) const
    {
        if ( kind == User )
        {
            *static_cast<XUserHandle *>( buffer ) = s_user;
        }
        else if ( kind == Token )
        {
            auto *data = static_cast<XUserGetTokenAndSignatureData *>( buffer );
            char *strings = reinterpret_cast<char *>( data + 1 );
            memcpy( strings, token.c_str(), token.size() + 1 );
            memcpy( strings + token.size() + 1, signature.c_str(), signature.size() + 1 );
            data->token = strings, data->tokenSize = token.size() + 1;
            data->signature = strings + token.size() + 1, data->signatureSize = signature.size() + 1;
        }
        else
        {
            auto *data = static_cast<XUserGetTokenAndSignatureUtf16Data *>( buffer );
            WCHAR *strings = reinterpret_cast<WCHAR *>( data + 1 );
            memcpy( strings, tokenW.c_str(), ( tokenW.size() + 1 ) * sizeof( WCHAR ) );
            memcpy( strings + tokenW.size() + 1, signatureW.c_str(), ( signatureW.size() + 1 ) * sizeof( WCHAR ) );
            data->token = strings, data->tokenCount = ( tokenW.size() + 1 ) * sizeof( WCHAR );
            data->signature = strings + tokenW.size() + 1, data->signatureCount = ( signatureW.size() + 1 ) * sizeof( WCHAR );
        }
    }
};

static void CALLBACK RunJob( PTP_CALLBACK_INSTANCE instance, void *context )
{
    auto *job = static_cast<Job *>( context );
    CallbackMayRunLong( instance );
    HRESULT hr = job->work( *job );
    SIZE_T size = SUCCEEDED( hr ) ? job->ResultSize() : 0;
    XAsyncComplete( job->async, hr, size ); // the job may be gone after this
}

static HRESULT CALLBACK JobProvider( XAsyncOp op, const XAsyncProviderData *data )
{
    auto *job = static_cast<Job *>( data->context );
    switch ( op )
    {
    case XAsyncOp::Begin:
        job->async = data->async;
        return TrySubmitThreadpoolCallback( RunJob, job, nullptr ) ? S_OK : HRESULT_FROM_WIN32( GetLastError() );
    case XAsyncOp::GetResult:
        job->Fill( data->buffer );
        return S_OK;
    case XAsyncOp::Cleanup:
        delete job;
        return S_OK;
    case XAsyncOp::Cancel:
        // A UI add closes its window and completes with E_ABORT; other work can't be stopped and completes by itself.
        if ( job->cancel ) SetEvent( job->cancel );
        return S_OK;
    default: // nothing is scheduled, so no DoWork
        return S_OK;
    }
}

static HRESULT BeginJob( XAsyncBlock *async, const void *identity, const char *name, Job *job )
{
    if ( !async )
    {
        delete job;
        return E_INVALIDARG;
    }
    HRESULT hr = XAsyncBegin( async, job, identity, name, JobProvider );
    if ( FAILED( hr ) ) delete job; // the provider never saw it
    return hr;
}

static HRESULT BeginAddUser( XAsyncBlock *async, bool silent, const void *identity, const char *name )
{
    auto *job = new Job;
    if ( !silent && !( job->cancel = CreateEventW( nullptr, TRUE, FALSE, nullptr ) ) )
    {
        delete job;
        return HRESULT_FROM_WIN32( GetLastError() );
    }
    job->work = [silent]( Job &job ) {
        bool again = false;
        HRESULT hr = AddUser( silent, job.cancel, again );
        if ( again ) FireChangeEvent( XUserChangeEvent::SignedInAgain ); // after AddUser let go of s_signInLock
        return hr;
    };
    return BeginJob( async, identity, name, job );
}

static std::wstring WideFromUtf8( const std::string &text )
{
    int size = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0 );
    std::wstring out( size, L'\0' );
    MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), out.data(), size );
    return out;
}

static std::string Utf8FromWide( const WCHAR *text )
{
    int size = WideCharToMultiByte( CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr );
    if ( size <= 0 ) return {};
    std::string out( size, '\0' );
    WideCharToMultiByte( CP_UTF8, 0, text, -1, out.data(), size, nullptr, nullptr );
    out.resize( size - 1 );
    return out;
}

// XUserGetTokenAndSignature(Utf16)Async for a signed-in user: the XSTS token for the URL's relying party, as
// "XBL3.0 x=<userhash>;<token>", and the Signature header for the request, signed with the device key.
static HRESULT BeginTokenRequest( const std::shared_ptr<Account> &account, XUserGetTokenAndSignatureOptions options, std::string method,
                                  std::string url, SIZE_T bodySize, const void *bodyBuffer, XAsyncBlock *async, bool utf16 )
{
    if ( method.empty() || url.empty() || ( bodySize && !bodyBuffer ) ) return E_INVALIDARG;
    static std::atomic<int> logged{ 0 };
    bool force = (UINT32)options & (UINT32)XUserGetTokenAndSignatureOptions::ForceRefresh;
    std::vector<uint8_t> body( (const uint8_t *)bodyBuffer, (const uint8_t *)bodyBuffer + bodySize );

    auto *job = new Job;
    job->kind = utf16 ? Job::TokenUtf16 : Job::Token;
    job->work = [account, force, method = std::move( method ), url = std::move( url ), body = std::move( body )]( Job &job ) {
        std::string rp = IsAchievementsUrl( url ) ? std::string( AchievementsTokenKey ) : RelyingPartyForUrl( url );
        CachedToken token;
        HRESULT hr = account->session.GetToken( rp, token, force );
        std::string signature;
        if ( SUCCEEDED( hr ) ) job.token = "XBL3.0 x=" + token.userHash + ";" + token.token;
        if ( SUCCEEDED( hr ) ) hr = account->session.Sign( method.c_str(), url.c_str(), job.token, body, signature );
        if ( ++logged <= kLogFirst || FAILED( hr ) )
            INFO( "token for %s%s: %#lx\n", rp.c_str(), force ? " (forced refresh)" : "", hr );
        if ( FAILED( hr ) )
        {
            if ( account->session.SignInRefused() ) SignOut( account );
            return hr;
        }
        job.signature = signature;
        if ( job.kind == Job::TokenUtf16 )
        {
            job.tokenW = WideFromUtf8( job.token ), job.signatureW = WideFromUtf8( signature );
            job.token.clear();
        }
        return S_OK;
    };
    return BeginJob( async, utf16 ? &s_tokenUtf16Identity : &s_tokenIdentity,
                     utf16 ? "XUserGetTokenAndSignatureUtf16Async" : "XUserGetTokenAndSignatureAsync", job );
}

static HRESULT TokenResult( XAsyncBlock *async, const void *identity, SIZE_T bufferSize, void *buffer, void **ptrToBuffer, SIZE_T *bufferUsed )
{
    if ( ptrToBuffer ) *ptrToBuffer = nullptr;
    if ( bufferUsed ) *bufferUsed = 0;
    HRESULT hr = XAsyncGetResult( async, identity, bufferSize, buffer, bufferUsed );
    if ( SUCCEEDED( hr ) && ptrToBuffer ) *ptrToBuffer = buffer;
    return hr;
}

class XUserImpl :
    public IXUserImpl6,
    public IXUserGamertagImpl
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        XCall c( "IXUserImpl6", 0, "QueryInterface" ); c.args( "iid %s", debugstr_guid( &iid ) );

        if (!out) return c.done( E_POINTER );
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IInspectable ) ||
             iid == __uuidof( IAgileObject ) ||
             iid == __uuidof( IXUserImpl ) ||
             iid == __uuidof( IXUserImpl2 ) ||
             iid == __uuidof( IXUserImpl3 ) ||
             iid == __uuidof( IXUserImpl4 ) ||
             iid == __uuidof( IXUserImpl5 ) ||
             iid == __uuidof( IXUserImpl6 ) )
        {
            AddRef();
            *out = static_cast<IXUserImpl6 *>(this);
            return c.done( S_OK );
        }

        if ( iid == __uuidof( IXUserGamertagImpl ) )
        {
            AddRef();
            *out = static_cast<IXUserGamertagImpl *>(this);
            return c.done( S_OK );
        }

        FIXME( "%s not implemented, returning E_NOINTERFACE.\n", debugstr_guid( &iid ) );
        *out = nullptr;
        return c.done( E_NOINTERFACE );
    }

    ULONG WINAPI
    AddRef() noexcept override
    {
        ULONG curr = static_cast<ULONG>(++ref);
        TRACE( "iface %p increasing refcount to %lu.\n", this, curr );
        return curr;
    }

    ULONG WINAPI
    Release() noexcept override
    {
        ULONG curr = static_cast<ULONG>(--ref);
        TRACE( "iface %p decreasing refcount to %lu.\n", this, curr );

        // Polymorphic classes should not be deleted.
        return curr;
    }

    HRESULT WINAPI XUserDuplicateHandle( XUserHandle handle, XUserHandle *duplicatedHandle ) override
    {
        XCall c( "IXUserImpl6", 3, "XUserDuplicateHandle" ); c.args( "handle %p, duplicatedHandle %p\n", handle, duplicatedHandle );
        if ( duplicatedHandle ) *duplicatedHandle = nullptr;
        if ( !KnownUser( handle ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !duplicatedHandle ) return c.done( E_POINTER );
        *duplicatedHandle = s_user; // one static user: nothing to count
        return c.done( S_OK );
    }

    void WINAPI XUserCloseHandle( XUserHandle user ) override
    {
        XCall c( "IXUserImpl6", 4, "XUserCloseHandle" ); c.args( "user %p\n", user );
        c.done( 0 );
    }

    INT32 WINAPI XUserCompare( XUserHandle user1, XUserHandle user2 ) override
    {
        XCall c( "IXUserImpl6", 5, "XUserCompare" ); c.args( "user1 %p, user2 %p\n", user1, user2 );
        return c.done( user1 == user2 ? 0 : ( user1 < user2 ? -1 : 1 ) );
    }

    HRESULT WINAPI XUserGetMaxUsers( UINT32 *maxUsers ) override
    {
        XCall c( "IXUserImpl6", 6, "XUserGetMaxUsers" ); c.args( "maxUsers %p.\n", maxUsers );
        if ( !maxUsers ) return c.done( E_POINTER );
        *maxUsers = 1;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserAddAsync( XUserAddOptions options, XAsyncBlock *async ) override
    {
        bool silent = (UINT32)options & (UINT32)XUserAddOptions::AddDefaultUserSilently;
        XCall c( "IXUserImpl6", 7, "XUserAddAsync" ); c.args( "options %#x, async %p: %s\n", (UINT32)options, async, silent ? "silent sign-in" : "sign-in window" );
        return c.done( BeginAddUser( async, silent, &s_userAddIdentity, "XUserAddAsync" ) );
    }

    HRESULT WINAPI XUserAddResult( XAsyncBlock *async, XUserHandle *newUser ) override
    {
        XCall c( "IXUserImpl6", 8, "XUserAddResult" ); c.args( "async %p, newUser %p\n", async, newUser );
        if ( newUser ) *newUser = nullptr;
        return c.done( XAsyncGetResult( async, &s_userAddIdentity, newUser ? sizeof( XUserHandle ) : 0, newUser, nullptr ) );
    }

    HRESULT WINAPI XUserGetLocalId( XUserHandle user, XUserLocalId *userLocalId ) override
    {
        XCall c( "IXUserImpl6", 9, "XUserGetLocalId" ); c.args( "user %p, userLocalId %p\n", user, userLocalId );
        if ( userLocalId ) userLocalId->value = 0;
        if ( !KnownUser( user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !userLocalId ) return c.done( E_POINTER );
        userLocalId->value = s_localId;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserFindUserByLocalId( XUserLocalId userLocalId, XUserHandle *handle ) override
    {
        XCall c( "IXUserImpl6", 10, "XUserFindUserByLocalId" ); c.args( "userLocalId %llu, handle %p\n", userLocalId.value, handle );
        if ( handle ) *handle = nullptr;
        if ( userLocalId.value != s_localId || !SignedInAccount( s_user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !handle ) return c.done( E_POINTER );
        *handle = s_user;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserGetId( XUserHandle user, UINT64 *userId ) override
    {
        XCall c( "IXUserImpl6", 11, "XUserGetId" ); c.args( "user %p, userId %p\n", user, userId );
        CachedToken identity;
        if ( userId ) *userId = 0;
        if ( !KnownUser( user, &identity ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !userId ) return c.done( E_POINTER );
        *userId = strtoull( identity.xuid.c_str(), nullptr, 10 );
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserFindUserById( UINT64 userId, XUserHandle *handle ) override
    {
        XCall c( "IXUserImpl6", 12, "XUserFindUserById" ); c.args( "userId %llu, handle %p\n", userId, handle );
        CachedToken identity;
        if ( handle ) *handle = nullptr;
        if ( !SignedInAccount( s_user ) || !KnownUser( s_user, &identity ) || strtoull( identity.xuid.c_str(), nullptr, 10 ) != userId )
            return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !handle ) return c.done( E_POINTER );
        *handle = s_user;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserGetIsGuest( XUserHandle user, BOOLEAN *isGuest ) override
    {
        XCall c( "IXUserImpl6", 13, "XUserGetIsGuest" ); c.args( "user %p, isGuest %p\n", user, isGuest );
        if ( isGuest ) *isGuest = FALSE;
        if ( !KnownUser( user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        return c.done( isGuest ? S_OK : E_POINTER );
    }

    HRESULT WINAPI XUserGetState( XUserHandle user, XUserState *state ) override
    {
        XCall c( "IXUserImpl6", 14, "XUserGetState" ); c.args( "user %p, state %p\n", user, state );
        if ( state ) *state = XUserState::SignedOut;
        if ( !KnownUser( user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !state ) return c.done( E_POINTER );
        if ( SignedInAccount( user ) ) *state = XUserState::SignedIn;
        return c.done( S_OK );
    }

    HRESULT WINAPI __PADDING__() override
    {
        XCall c( "IXUserImpl6", 15, "__PADDING__" ); c.args( "padding function called, unknown purpose" );
        return c.done( E_NOTIMPL );
    }

    HRESULT WINAPI XUserGetGamerPictureAsync( XUserHandle user, XUserGamerPictureSize pictureSize, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 16, "XUserGetGamerPictureAsync" ); c.args( "user %p, pictureSize %d, async %p (offline)\n", user, (int)pictureSize, async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetGamerPictureResultSize( XAsyncBlock *async, SIZE_T *bufferSize ) override
    {
        XCall c( "IXUserImpl6", 17, "XUserGetGamerPictureResultSize" ); c.args( "async %p, bufferSize %p (offline)\n", async, bufferSize );
        if ( bufferSize ) *bufferSize = 0;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetGamerPictureResult( XAsyncBlock *async, SIZE_T bufferSize, void *buffer, SIZE_T *bufferUsed ) override
    {
        XCall c( "IXUserImpl6", 18, "XUserGetGamerPictureResult" ); c.args( "async %p, bufferSize %llu, buffer %p, bufferUsed %p (offline)\n", async, (unsigned long long)bufferSize, buffer, bufferUsed );
        if ( bufferUsed ) *bufferUsed = 0;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetAgeGroup( XUserHandle user, XUserAgeGroup *ageGroup ) override
    {
        XCall c( "IXUserImpl6", 19, "XUserGetAgeGroup" ); c.args( "user %p, ageGroup %p\n", user, ageGroup );
        if ( ageGroup ) *ageGroup = XUserAgeGroup::Unknown;
        if ( !KnownUser( user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !ageGroup ) return c.done( E_POINTER );
        *ageGroup = XUserAgeGroup::Adult;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserCheckPrivilege( XUserHandle user, XUserPrivilegeOptions options, XUserPrivilege privilege, BOOLEAN *hasPrivilege, XUserPrivilegeDenyReason *reason ) override
    {
        XCall c( "IXUserImpl6", 20, "XUserCheckPrivilege" ); c.args( "user %p, options %d, privilege %d, hasPrivilege %p, reason %p\n", user, (int)options, (int)privilege, hasPrivilege, reason );
        if ( hasPrivilege ) *hasPrivilege = FALSE;
        if ( reason ) *reason = XUserPrivilegeDenyReason::Unknown;
        if ( !SignedInAccount( user ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !hasPrivilege ) return c.done( E_POINTER );
        *hasPrivilege = TRUE;
        if ( reason ) *reason = XUserPrivilegeDenyReason::None;
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserResolvePrivilegeWithUiAsync( XUserHandle user, XUserPrivilegeOptions options, XUserPrivilege privilege, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 21, "XUserResolvePrivilegeWithUiAsync" ); c.args( "user %p, options %d, privilege %d, async %p (offline)\n", user, (int)options, (int)privilege, async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserResolvePrivilegeWithUiResult( XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 22, "XUserResolvePrivilegeWithUiResult" ); c.args( "async %p (offline)\n", async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureAsync( XUserHandle user, XUserGetTokenAndSignatureOptions options, const char *method, const char *url, SIZE_T headerCount, const XUserGetTokenAndSignatureHttpHeader *headers, SIZE_T bodySize, const void *bodyBuffer, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 23, "XUserGetTokenAndSignatureAsync" ); c.args( "user %p, options %d, method %s, url %s, body %llu bytes, async %p\n", user, (int)options, method ? method : "(null)", UrlHostPath( url ).c_str(), (unsigned long long)bodySize, async );
        auto account = SignedInAccount( user );
        if ( !account ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !method || !url ) return c.done( E_INVALIDARG );
        return c.done( BeginTokenRequest( account, options, method, url, bodySize, bodyBuffer, async, false ) );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureResultSize( XAsyncBlock *async, SIZE_T *bufferSize ) override
    {
        XCall c( "IXUserImpl6", 24, "XUserGetTokenAndSignatureResultSize" ); c.args( "async %p, bufferSize %p\n", async, bufferSize );
        if ( bufferSize ) *bufferSize = 0;
        return c.done( XAsyncGetResultSize( async, bufferSize ) );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureResult( XAsyncBlock *async, SIZE_T bufferSize, void *buffer, XUserGetTokenAndSignatureData **ptrToBuffer, SIZE_T *bufferUsed ) override
    {
        XCall c( "IXUserImpl6", 25, "XUserGetTokenAndSignatureResult" ); c.args( "async %p, bufferSize %llu, buffer %p, ptrToBuffer %p, bufferUsed %p\n", async, (unsigned long long)bufferSize, buffer, ptrToBuffer, bufferUsed );
        return c.done( TokenResult( async, &s_tokenIdentity, bufferSize, buffer, (void **)ptrToBuffer, bufferUsed ) );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureUtf16Async( XUserHandle user, XUserGetTokenAndSignatureOptions options, const WCHAR *method, const WCHAR *url, SIZE_T headerCount, const XUserGetTokenAndSignatureUtf16HttpHeader *headers, SIZE_T bodySize, const void *bodyBuffer, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 26, "XUserGetTokenAndSignatureUtf16Async" ); c.args( "user %p, options %d, method %s, url %s, body %llu bytes, async %p\n", user, (int)options, UrlHostPath( method ).c_str(), UrlHostPath( url ).c_str(), (unsigned long long)bodySize, async );
        auto account = SignedInAccount( user );
        if ( !account ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !method || !url ) return c.done( E_INVALIDARG );
        return c.done( BeginTokenRequest( account, options, Utf8FromWide( method ), Utf8FromWide( url ), bodySize, bodyBuffer, async, true ) );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureUtf16ResultSize( XAsyncBlock *async, SIZE_T *bufferSize ) override
    {
        XCall c( "IXUserImpl6", 27, "XUserGetTokenAndSignatureUtf16ResultSize" ); c.args( "async %p, bufferSize %p\n", async, bufferSize );
        if ( bufferSize ) *bufferSize = 0;
        return c.done( XAsyncGetResultSize( async, bufferSize ) );
    }

    HRESULT WINAPI XUserGetTokenAndSignatureUtf16Result( XAsyncBlock *async, SIZE_T bufferSize, void *buffer, XUserGetTokenAndSignatureUtf16Data **ptrToBuffer, SIZE_T *bufferUsed ) override
    {
        XCall c( "IXUserImpl6", 28, "XUserGetTokenAndSignatureUtf16Result" ); c.args( "async %p, bufferSize %llu, buffer %p, ptrToBuffer %p, bufferUsed %p\n", async, (unsigned long long)bufferSize, buffer, ptrToBuffer, bufferUsed );
        return c.done( TokenResult( async, &s_tokenUtf16Identity, bufferSize, buffer, (void **)ptrToBuffer, bufferUsed ) );
    }

    HRESULT WINAPI XUserResolveIssueWithUiAsync( XUserHandle user, const char *url, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 29, "XUserResolveIssueWithUiAsync" ); c.args( "user %p, url %s, async %p (offline)\n", user, UrlHostPath( url ).c_str(), async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserResolveIssueWithUiResult( XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 30, "XUserResolveIssueWithUiResult" ); c.args( "async %p (offline)\n", async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserResolveIssueWithUiUtf16Async( XUserHandle user, const WCHAR *url, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 31, "XUserResolveIssueWithUiUtf16Async" ); c.args( "user %p, url %s, async %p (offline)\n", user, UrlHostPath( url ).c_str(), async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserResolveIssueWithUiUtf16Result( XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 32, "XUserResolveIssueWithUiUtf16Result" ); c.args( "async %p (offline)\n", async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserRegisterForChangeEvent( XTaskQueueHandle queue, void *context, XUserChangeEventCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        // Fires SignedOut when Microsoft stops accepting the sign-in, SignedInAgain when a user signs in after that.
        XCall c( "IXUserImpl6", 33, "XUserRegisterForChangeEvent" ); c.args( "queue %p, context %p, callback %p, token %p\n", queue, context, callback, token );
        if ( !callback || !token ) return c.done( E_INVALIDARG );
        XTaskQueueHandle own = nullptr;
        if ( queue ? FAILED( XTaskQueueDuplicateHandle( queue, &own ) ) : !XTaskQueueGetCurrentProcessTaskQueue( &own ) ) own = nullptr;
        NewToken( token );
        std::lock_guard guard( s_lock );
        s_changeRegistrations.push_back( { token->token, own, context, callback } );
        return c.done( S_OK );
    }

    BOOLEAN WINAPI XUserUnregisterForChangeEvent( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        XCall c( "IXUserImpl6", 34, "XUserUnregisterForChangeEvent" ); c.args( "token %llu, wait %d\n", token.token, wait );
        XTaskQueueHandle queue = nullptr;
        {
            std::lock_guard guard( s_lock );
            for ( auto r = s_changeRegistrations.begin(); r != s_changeRegistrations.end(); ++r )
                if ( r->token == token.token )
                {
                    queue = r->queue;
                    s_changeRegistrations.erase( r );
                    break;
                }
        }
        if ( queue ) XTaskQueueCloseHandle( queue );
        return c.done( TRUE );
    }

    HRESULT WINAPI XUserGetSignOutDeferral( XUserSignOutDeferralHandle *deferral ) override
    {
        XCall c( "IXUserImpl6", 35, "XUserGetSignOutDeferral" ); c.args( "deferral %p.\n", deferral );
        if ( deferral ) *deferral = NULL;
        return c.done( E_GAMEUSER_DEFERRAL_NOT_AVAILABLE );
    }

    void WINAPI XUserCloseSignOutDeferralHandle( XUserSignOutDeferralHandle deferral ) override
    {
        XCall c( "IXUserImpl6", 36, "XUserCloseSignOutDeferralHandle" ); c.args( "deferral %p.\n", deferral );
        c.done( 0 );
    }

    HRESULT WINAPI XUserAddByIdWithUiAsync( UINT64 userId, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 37, "XUserAddByIdWithUiAsync" ); c.args( "userId %llu, async %p: sign-in window\n", userId, async );
        return c.done( BeginAddUser( async, false, &s_userAddByIdIdentity, "XUserAddByIdWithUiAsync" ) );
    }

    HRESULT WINAPI XUserAddByIdWithUiResult( XAsyncBlock *async, XUserHandle *newUser ) override
    {
        XCall c( "IXUserImpl6", 38, "XUserAddByIdWithUiResult" ); c.args( "async %p, newUser %p\n", async, newUser );
        if ( newUser ) *newUser = nullptr;
        return c.done( XAsyncGetResult( async, &s_userAddByIdIdentity, newUser ? sizeof( XUserHandle ) : 0, newUser, nullptr ) );
    }

    HRESULT WINAPI XUserGetMsaTokenSilentlyAsync( XUserHandle user, XUserGetMsaTokenSilentlyOptions options, const char *scope, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 39, "XUserGetMsaTokenSilentlyAsync" ); c.args( "user %p, options %u, scope %s, async %p (offline)\n", user, (int)options, scope ? scope : "(null)", async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetMsaTokenSilentlyResult( XAsyncBlock *async, SIZE_T resultTokenSize, char *resultToken, SIZE_T *resultTokenUsed ) override
    {
        XCall c( "IXUserImpl6", 40, "XUserGetMsaTokenSilentlyResult" ); c.args( "async %p, resultTokenSize %llu, resultToken %p, resultTokenUsed %p (offline)\n", async, (unsigned long long)resultTokenSize, resultToken, resultTokenUsed );
        if ( resultToken && resultTokenSize ) resultToken[0] = '\0';
        if ( resultTokenUsed ) *resultTokenUsed = 0;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserGetMsaTokenSilentlyResultSize( XAsyncBlock *async, SIZE_T *tokenSize ) override
    {
        XCall c( "IXUserImpl6", 41, "XUserGetMsaTokenSilentlyResultSize" ); c.args( "async %p, tokenSize %p (offline)\n", async, tokenSize );
        if ( tokenSize ) *tokenSize = 0;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    BOOLEAN WINAPI XUserIsStoreUser( XUserHandle user ) override
    {
        XCall c( "IXUserImpl6", 42, "XUserIsStoreUser" ); c.args( "user %p (offline)\n", user );
        return c.done( FALSE );
    }

    HRESULT WINAPI XUserPlatformRemoteConnectSetEventHandlers( XTaskQueueHandle queue, XUserPlatformRemoteConnectEventHandlers *handlers ) override
    {
        XCall c( "IXUserImpl6", 43, "XUserPlatformRemoteConnectSetEventHandlers" ); c.args( "queue %p, handlers %p (offline, never fires)\n", queue, handlers );
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserPlatformRemoteConnectCancelPrompt( XUserPlatformOperation operation ) override
    {
        XCall c( "IXUserImpl6", 44, "XUserPlatformRemoteConnectCancelPrompt" ); c.args( "operation %p (offline)\n", operation );
        return c.done( E_INVALIDARG );
    }

    HRESULT WINAPI XUserPlatformSpopPromptSetEventHandlers( XTaskQueueHandle queue, XUserPlatformSpopPromptEventHandler *handler, void *context ) override
    {
        XCall c( "IXUserImpl6", 45, "XUserPlatformSpopPromptSetEventHandlers" ); c.args( "queue %p, handler %p, context %p (offline, never fires)\n", queue, handler, context );
        return c.done( S_OK );
    }

    HRESULT WINAPI XUserPlatformSpopPromptComplete( XUserPlatformOperation operation, XUserPlatformOperationResult result ) override
    {
        XCall c( "IXUserImpl6", 46, "XUserPlatformSpopPromptComplete" ); c.args( "operation %p, result %d (offline)\n", operation, (int)result );
        return c.done( E_INVALIDARG );
    }

    BOOLEAN WINAPI XUserIsSignOutPresent() override
    {
        XCall c( "IXUserImpl6", 47, "XUserIsSignOutPresent" ); c.args( "\n" );
        return c.done( FALSE );
    }

    HRESULT WINAPI XUserSignOutAsync( XUserHandle user, XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 48, "XUserSignOutAsync" ); c.args( "user %p, async %p (offline)\n", user, async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserSignOutResult( XAsyncBlock *async ) override
    {
        XCall c( "IXUserImpl6", 49, "XUserSignOutResult" ); c.args( "async %p (offline)\n", async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    // IXUserGamertagImpl
    HRESULT WINAPI XUserGetGamertag( XUserHandle user, XUserGamertagComponent gamertagComponent, SIZE_T gamertagSize, char *gamertag, SIZE_T *gamertagUsed ) override
    {
        XCall c( "IXUserGamertagImpl", 3, "XUserGetGamertag" ); c.args( "user %p, gamertagComponent %d, gamertagSize %llu, gamertag %p, gamertagUsed %p\n", user, (int)gamertagComponent, (unsigned long long)gamertagSize, gamertag, gamertagUsed );
        CachedToken identity;
        if ( gamertag && gamertagSize ) gamertag[0] = '\0';
        if ( gamertagUsed ) *gamertagUsed = 0;
        if ( !KnownUser( user, &identity ) ) return c.done( E_GAMEUSER_USER_NOT_FOUND );
        if ( !gamertag ) return c.done( E_POINTER );
        // One gamertag from Xbox (gtg): every form is it, but the suffix, which is empty (as native5 does).
        std::string value;
        switch ( gamertagComponent )
        {
        case XUserGamertagComponent::Classic:
        case XUserGamertagComponent::Modern:
        case XUserGamertagComponent::UniqueModern: value = identity.gamertag; break;
        case XUserGamertagComponent::ModernSuffix: break;
        default: return c.done( E_INVALIDARG );
        }
        if ( gamertagUsed ) *gamertagUsed = value.size() + 1;
        if ( gamertagSize < value.size() + 1 ) return c.done( E_NOT_SUFFICIENT_BUFFER );
        memcpy( gamertag, value.c_str(), value.size() + 1 );
        return c.done( S_OK );
    }

private:
    std::atomic_long ref{ 1 };
};

class XUserDeviceImpl :
    public IXUserDeviceImpl2
{
public:
    HRESULT WINAPI QueryInterface( REFIID iid, void **out ) noexcept override
    {
        XCall c( "IXUserDeviceImpl2", 0, "QueryInterface" ); c.args( "iid %s", debugstr_guid( &iid ) );

        if (!out) return c.done( E_POINTER );
        *out = nullptr;

        if ( iid == __uuidof( IUnknown ) ||
             iid == __uuidof( IInspectable ) ||
             iid == __uuidof( IAgileObject ) ||
             iid == __uuidof( IXUserDeviceImpl ) ||
             iid == __uuidof( IXUserDeviceImpl2 ) )
        {
            AddRef();
            *out = static_cast<IXUserDeviceImpl2 *>(this);
            return c.done( S_OK );
        }

        FIXME( "%s not implemented, returning E_NOINTERFACE.\n", debugstr_guid( &iid ) );
        *out = nullptr;
        return c.done( E_NOINTERFACE );
    }

    ULONG WINAPI
    AddRef() noexcept override
    {
        ULONG curr = static_cast<ULONG>(++ref);
        TRACE( "iface %p increasing refcount to %lu.\n", this, curr );
        return curr;
    }

    ULONG WINAPI
    Release() noexcept override
    {
        ULONG curr = static_cast<ULONG>(--ref);
        TRACE( "iface %p decreasing refcount to %lu.\n", this, curr );

        // Polymorphic classes should not be deleted.
        return curr;
    }

    HRESULT WINAPI XUserFindForDevice( const APP_LOCAL_DEVICE_ID *deviceId, XUserHandle *handle ) override
    {
        XCall c( "IXUserDeviceImpl2", 3, "XUserFindForDevice" ); c.args( "deviceId %p, handle %p (offline)\n", deviceId, handle );
        if ( handle ) *handle = nullptr;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserRegisterForDeviceAssociationChanged( XTaskQueueHandle queue, void *context, XUserDeviceAssociationChangedCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        XCall c( "IXUserDeviceImpl2", 4, "XUserRegisterForDeviceAssociationChanged" ); c.args( "queue %p, context %p, callback %p, token %p (offline, never fires)\n", queue, context, callback, token );
        if ( !callback || !token ) return c.done( E_INVALIDARG );
        NewToken( token );
        return c.done( S_OK );
    }

    BOOLEAN WINAPI XUserUnregisterForDeviceAssociationChanged( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        XCall c( "IXUserDeviceImpl2", 5, "XUserUnregisterForDeviceAssociationChanged" ); c.args( "token %llu, wait %d\n", token.token, wait );
        return c.done( TRUE );
    }

    HRESULT WINAPI XUserGetDefaultAudioEndpointUtf16( XUserLocalId user, XUserDefaultAudioEndpointKind defaultAudioEndpointKind, SIZE_T endpointIdUtf16Count, WCHAR *endpointIdUtf16, SIZE_T *endpointIdUtf16Used ) override
    {
        XCall c( "IXUserDeviceImpl2", 6, "XUserGetDefaultAudioEndpointUtf16" ); c.args( "user %llu, kind %d, count %llu, endpointIdUtf16 %p, endpointIdUtf16Used %p (offline)\n", user.value, (int)defaultAudioEndpointKind, (unsigned long long)endpointIdUtf16Count, endpointIdUtf16, endpointIdUtf16Used );
        if ( endpointIdUtf16 && endpointIdUtf16Count ) endpointIdUtf16[0] = 0;
        if ( endpointIdUtf16Used ) *endpointIdUtf16Used = 0;
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserRegisterForDefaultAudioEndpointUtf16Changed( XTaskQueueHandle queue, void *context, XUserDefaultAudioEndpointUtf16ChangedCallback *callback, XTaskQueueRegistrationToken *token ) override
    {
        XCall c( "IXUserDeviceImpl2", 7, "XUserRegisterForDefaultAudioEndpointUtf16Changed" ); c.args( "queue %p, context %p, callback %p, token %p (offline, never fires)\n", queue, context, callback, token );
        if ( !callback || !token ) return c.done( E_INVALIDARG );
        NewToken( token );
        return c.done( S_OK );
    }

    BOOLEAN WINAPI XUserUnregisterForDefaultAudioEndpointUtf16Changed( XTaskQueueRegistrationToken token, BOOLEAN wait ) override
    {
        XCall c( "IXUserDeviceImpl2", 8, "XUserUnregisterForDefaultAudioEndpointUtf16Changed" ); c.args( "token %llu, wait %d\n", token.token, wait );
        return c.done( TRUE );
    }

    HRESULT WINAPI XUserFindControllerForUserWithUiAsync( XUserHandle user, XAsyncBlock *async ) override
    {
        XCall c( "IXUserDeviceImpl2", 9, "XUserFindControllerForUserWithUiAsync" ); c.args( "user %p, async %p (offline)\n", user, async );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

    HRESULT WINAPI XUserFindControllerForUserWithUiResult( XAsyncBlock *async, APP_LOCAL_DEVICE_ID *deviceId ) override
    {
        XCall c( "IXUserDeviceImpl2", 10, "XUserFindControllerForUserWithUiResult" ); c.args( "async %p, deviceId %p (offline)\n", async, deviceId );
        return c.done( E_GAMEUSER_USER_NOT_FOUND );
    }

private:
    std::atomic_long ref{ 1 };
};

static XUserImpl g_x_user;
static XUserDeviceImpl g_x_user_device;

IXUserImpl6 *x_user = static_cast<IXUserImpl6*>(&g_x_user);
IXUserDeviceImpl2 *x_user_device = static_cast<IXUserDeviceImpl2*>(&g_x_user_device);
