/*
 * gdkpickers: the pick itself, handed to Wine's own common dialogs (GetOpenFileNameW / GetSaveFileNameW) on a thread
 * of its own (or Windows' newer dialog when Ferry's Explorer file dialogs setting is off), and the probe's test hook.
 * No dialog of our own: Wine draws it, we pass the chosen path back.
 *
 * Filters, default extension and the dialog flags are ported from BedrockOnLinux patches 0002 (the single-file open
 * dialog) and 0010 (the save dialog), Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt). Unlike patch 0010, an existing file is never opened for writing.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#include "Dialog.h"

#include <commdlg.h>
#include <objbase.h>
#include <shobjidl.h>

#include <algorithm>
#include <memory>

// ------------------------------------------------------------
// Filters
// ------------------------------------------------------------

static std::wstring Pattern( const std::wstring &extension )
{
    if ( extension.empty() || extension == L"*" || extension == L"*.*" || extension == L".*" ) return L"*.*";
    if ( extension[0] == L'*' ) return extension;
    if ( extension[0] == L'.' ) return L"*" + extension;
    return L"*." + extension;
}

static std::wstring Patterns( const std::vector<std::wstring> &extensions )
{
    std::wstring joined;
    for ( const std::wstring &extension : extensions )
        joined += ( joined.empty() ? L"" : L";" ) + Pattern( extension );
    return joined;
}

static std::wstring Entry( const std::wstring &name, const std::wstring &patterns )
{
    return name + L'\0' + patterns + L'\0';
}

std::wstring OpenFilter( const std::vector<std::wstring> &extensions )
{
    std::wstring patterns = Patterns( extensions );
    if ( patterns.empty() || patterns == L"*.*" ) return Entry( L"All Files", L"*.*" );
    return Entry( L"Supported files (" + patterns + L")", patterns );
}

std::wstring SaveFilter( const std::vector<std::pair<std::wstring, std::vector<std::wstring>>> &choices )
{
    std::wstring filter;
    for ( const auto &choice : choices )
    {
        std::wstring patterns = Patterns( choice.second );
        if ( patterns.empty() ) continue;
        filter += Entry( choice.first.empty() ? patterns : choice.first, patterns );   // an empty name ends the list
    }
    return filter.empty() ? Entry( L"All Files", L"*.*" ) : filter;
}

std::wstring SaveExtension( const std::wstring &defaultExtension,
                            const std::vector<std::pair<std::wstring, std::vector<std::wstring>>> &choices )
{
    std::wstring extension = defaultExtension;
    if ( extension.empty() && !choices.empty() && !choices[0].second.empty() ) extension = choices[0].second[0];
    size_t start = extension.find_first_not_of( L"*." );
    return start == std::wstring::npos ? L"" : extension.substr( start );
}

// ------------------------------------------------------------
// The test hook: only a program that calls these exports can answer a pick, never a setting
// ------------------------------------------------------------

enum class Answer { None, Path, Cancel, Fail };

static SRWLOCK hookLock = SRWLOCK_INIT;
static Answer hookKind = Answer::None;
static std::wstring hookPath;

// A path: the next pick returns it without UI. nullptr: the next pick is dismissed. L"GDKPICKERS_TEST_FAIL": the next
// pick's dialog fails with E_FAIL.
extern "C" HRESULT WINAPI GdkPickersSetTestAnswer( const WCHAR *answer )
{
    AcquireSRWLockExclusive( &hookLock );
    hookKind = !answer ? Answer::Cancel : !wcscmp( answer, L"GDKPICKERS_TEST_FAIL" ) ? Answer::Fail : Answer::Path;
    hookPath = answer && hookKind == Answer::Path ? answer : L"";
    ReleaseSRWLockExclusive( &hookLock );
    LOG( "test answer set: %s", !answer ? "dismiss" : Utf8( std::wstring( answer ) ).c_str() );
    return S_OK;
}

extern "C" HRESULT WINAPI GdkPickersClearTestAnswer( void )
{
    AcquireSRWLockExclusive( &hookLock );
    hookKind = Answer::None;
    hookPath.clear();
    ReleaseSRWLockExclusive( &hookLock );
    return S_OK;
}

// ------------------------------------------------------------
// The dialog thread
// ------------------------------------------------------------

static LONG dialogOpen = 0;   // one dialog at a time

struct Job
{
    AsyncOp *op;                // one reference
    DialogRequest request;
    Answer answer;
    std::wstring answerPath;
};

// The macOS Downloads folder through Z:, from Wine's home mapping, else Z:\Users\<user>\Downloads; "" if neither exists.
static std::wstring DownloadsFolder()
{
    std::vector<std::wstring> candidates;
    WCHAR value[MAX_PATH];
    DWORD length = GetEnvironmentVariableW( L"WINEHOMEDIR", value, MAX_PATH );
    if ( length && length < MAX_PATH )
    {
        std::wstring home = value;
        if ( !home.compare( 0, 4, L"\\??\\" ) ) home.erase( 0, 4 );
        candidates.push_back( home + L"\\Downloads" );
    }
    length = GetEnvironmentVariableW( L"USERNAME", value, MAX_PATH );
    if ( length && length < MAX_PATH ) candidates.push_back( L"Z:\\Users\\" + std::wstring( value ) + L"\\Downloads" );
    for ( const std::wstring &folder : candidates )
    {
        DWORD attributes = GetFileAttributesW( folder.c_str() );
        if ( attributes != INVALID_FILE_ATTRIBUTES && ( attributes & FILE_ATTRIBUTE_DIRECTORY ) ) return folder;
    }
    return L"";
}

static std::string Printable( std::wstring filter )
{
    for ( WCHAR &c : filter ) if ( !c ) c = L'|';
    return Utf8( filter );
}

// Only a real file reaches the game. Wine's dialog can return a shell-namespace item (::{GUID}\...), and the game
// opens the path itself. Open: an existing file. Save: a name in a folder that exists.
static bool IsFilePath( const std::wstring &p, bool save )
{
    bool drive = p.size() >= 3 && iswalpha( p[0] ) && p[1] == L':' && p[2] == L'\\';
    bool unc = p.size() >= 2 && p[0] == L'\\' && p[1] == L'\\' && p.compare( 0, 4, L"\\\\?\\" );
    if ( !drive && !unc ) return false;
    if ( p.find( L"::" ) != std::wstring::npos ) return false;
    if ( !save )
    {
        DWORD attributes = GetFileAttributesW( p.c_str() );
        return attributes != INVALID_FILE_ATTRIBUTES && !( attributes & FILE_ATTRIBUTE_DIRECTORY );
    }
    size_t slash = p.rfind( L'\\' );
    DWORD attributes = GetFileAttributesW( p.substr( 0, slash + 1 ).c_str() );
    return attributes != INVALID_FILE_ATTRIBUTES && ( attributes & FILE_ATTRIBUTE_DIRECTORY );
}

// Ferry's Explorer file dialogs setting, when off, is FERRY_FILEDLG=off: the game then asks for Windows' newer dialog
// (IFileOpenDialog / IFileSaveDialog), which Wine draws as its plainer one, like any other program with that setting off.
static bool PlainDialog()
{
    WCHAR value[8];
    DWORD length = GetEnvironmentVariableW( L"FERRY_FILEDLG", value, 8 );
    return length && length < 8 && !_wcsicmp( value, L"off" );
}

// One pick with the newer dialog: true with `path` set when a file was chosen, false when dismissed or on `hr`'s error.
static bool ShowItemDialog( const DialogRequest &request, const std::wstring &folder, std::wstring &path, HRESULT &hr )
{
    hr = S_OK;
    IFileDialog *dialog = nullptr;
    hr = request.save ? CoCreateInstance( CLSID_FileSaveDialog, nullptr, CLSCTX_INPROC_SERVER, IID_IFileSaveDialog, (void **)&dialog )
                      : CoCreateInstance( CLSID_FileOpenDialog, nullptr, CLSCTX_INPROC_SERVER, IID_IFileOpenDialog, (void **)&dialog );
    if ( FAILED( hr ) ) return false;

    // The filter's "Name\0patterns\0" pairs as the dialog's file types.
    std::vector<COMDLG_FILTERSPEC> types;
    for ( const WCHAR *p = request.filter.c_str(); *p; )
    {
        const WCHAR *name = p;
        p += wcslen( p ) + 1;
        if ( !*p ) break;
        types.push_back( { name, p } );
        p += wcslen( p ) + 1;
    }
    DWORD options = 0;
    dialog->GetOptions( &options );
    dialog->SetOptions( options | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR |
                        ( request.save ? FOS_OVERWRITEPROMPT : FOS_FILEMUSTEXIST ) );
    if ( !types.empty() ) dialog->SetFileTypes( (UINT)types.size(), types.data() );
    if ( !request.fileName.empty() ) dialog->SetFileName( request.fileName.c_str() );
    if ( !request.defaultExtension.empty() ) dialog->SetDefaultExtension( request.defaultExtension.c_str() );
    IShellItem *start = nullptr;
    if ( !folder.empty() && SUCCEEDED( SHCreateItemFromParsingName( folder.c_str(), nullptr, IID_IShellItem, (void **)&start ) ) )
    {
        dialog->SetFolder( start );
        start->Release();
    }

    hr = dialog->Show( IsWindow( request.owner ) ? request.owner : nullptr );
    IShellItem *item = nullptr;
    if ( SUCCEEDED( hr ) ) hr = dialog->GetResult( &item );
    WCHAR *chosen = nullptr;
    if ( SUCCEEDED( hr ) ) hr = item->GetDisplayName( SIGDN_FILESYSPATH, &chosen );
    if ( chosen ) path = chosen;
    CoTaskMemFree( chosen );
    if ( item ) item->Release();
    dialog->Release();
    if ( hr == HRESULT_FROM_WIN32( ERROR_CANCELLED ) ) hr = S_OK;
    return SUCCEEDED( hr ) && !path.empty();
}

// Wine's dialog: S_OK with picked set, S_OK without it (dismissed), or the dialog's error.
static HRESULT ShowDialog( const DialogRequest &request, std::wstring &path, bool &picked )
{
    HRESULT com = CoInitializeEx( nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE );   // the shell view needs it
    std::wstring folder = DownloadsFolder();
    if ( PlainDialog() )
    {
        LOG( "%s dialog (newer dialog, Explorer file dialogs off): owner %p, filter \"%s\", folder \"%s\", name \"%s\"",
             request.save ? "save" : "open", (void *)request.owner, Printable( request.filter ).c_str(),
             folder.empty() ? "(dialog default)" : Utf8( folder ).c_str(), Utf8( request.fileName ).c_str() );
        HRESULT hr;
        for ( ;; )
        {
            path.clear();
            bool ok = ShowItemDialog( request, folder, path, hr );
            if ( !ok || IsFilePath( path, request.save ) )
            {
                picked = ok;
                break;
            }
            LOG( "%s dialog: \"%s\" is not a file on disk, asking again", request.save ? "save" : "open", Utf8( path ).c_str() );
            MessageBoxW( IsWindow( request.owner ) ? request.owner : nullptr,
                         L"That item isn't a file on disk. Choose a file in a folder such as Downloads.",
                         request.save ? L"Save" : L"Open", MB_OK | MB_ICONWARNING );
        }
        if ( SUCCEEDED( com ) ) CoUninitialize();
        if ( !picked ) LOG( "%s dialog: %s %#lx", request.save ? "save" : "open", FAILED( hr ) ? "failed" : "dismissed", (unsigned long)hr );
        return hr;
    }
    std::vector<WCHAR> buffer( 32768, 0 );
    auto resetBuffer = [&] {
        std::fill( buffer.begin(), buffer.end(), L'\0' );
        if ( request.fileName.size() < buffer.size() ) request.fileName.copy( buffer.data(), request.fileName.size() );
    };
    resetBuffer();

    OPENFILENAMEW dialog = {};
    dialog.lStructSize = sizeof( dialog );
    dialog.hwndOwner = request.owner;
    dialog.lpstrFilter = request.filter.c_str();
    dialog.nFilterIndex = 1;
    dialog.lpstrFile = buffer.data();
    dialog.nMaxFile = (DWORD)buffer.size();
    dialog.lpstrInitialDir = folder.empty() ? nullptr : folder.c_str();
    dialog.lpstrDefExt = request.defaultExtension.empty() ? nullptr : request.defaultExtension.c_str();
    dialog.Flags = OFN_EXPLORER | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_HIDEREADONLY |
                   ( request.save ? OFN_OVERWRITEPROMPT : OFN_FILEMUSTEXIST );
    LOG( "%s dialog: owner %p, filter \"%s\", folder \"%s\", name \"%s\", default extension \"%s\"",
         request.save ? "save" : "open", (void *)request.owner, Printable( request.filter ).c_str(),
         folder.empty() ? "(dialog default)" : Utf8( folder ).c_str(), Utf8( request.fileName ).c_str(),
         Utf8( request.defaultExtension ).c_str() );

    BOOL ok;
    for ( ;; )
    {
        ok = request.save ? GetSaveFileNameW( &dialog ) : GetOpenFileNameW( &dialog );
        if ( !ok || IsFilePath( buffer.data(), request.save ) ) break;
        LOG( "%s dialog: \"%s\" is not a file on disk, asking again", request.save ? "save" : "open",
             Utf8( std::wstring( buffer.data() ) ).c_str() );
        MessageBoxW( IsWindow( request.owner ) ? request.owner : nullptr,
                     L"That item isn't a file on disk. Choose a file in a folder such as Downloads.",
                     request.save ? L"Save" : L"Open", MB_OK | MB_ICONWARNING );
        resetBuffer();
    }
    DWORD error = ok ? 0 : CommDlgExtendedError();
    if ( SUCCEEDED( com ) ) CoUninitialize();
    if ( ok )
    {
        path = buffer.data();
        picked = true;
        return S_OK;
    }
    LOG( "%s dialog: %s %#lx", request.save ? "save" : "open", error ? "failed, CommDlgExtendedError" : "dismissed", error );
    return error ? HRESULT_FROM_WIN32( error ) : S_OK;
}

// A picked save file exists afterwards, as on Windows: created empty when missing. An existing file is never opened.
static HRESULT CreateIfMissing( const std::wstring &path, bool &created )
{
    created = false;
    HANDLE file = CreateFileW( path.c_str(), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                               nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr );
    DWORD error = file == INVALID_HANDLE_VALUE ? GetLastError() : 0;
    if ( file != INVALID_HANDLE_VALUE ) CloseHandle( file );
    LOG( "\"%s\": %s", Utf8( path ).c_str(), !error ? "created, empty" :
         error == ERROR_FILE_EXISTS || error == ERROR_ALREADY_EXISTS ? "exists, left as it is" : "could not be created" );
    created = !error;
    if ( !error || error == ERROR_FILE_EXISTS || error == ERROR_ALREADY_EXISTS ) return S_OK;
    return HRESULT_FROM_WIN32( error );
}

// The file this pick just created, left behind by a cancel race: removed only while it is still empty.
static void RemoveIfEmpty( const std::wstring &path )
{
    HANDLE file = CreateFileW( path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                               OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr );
    if ( file == INVALID_HANDLE_VALUE ) return;
    LARGE_INTEGER size = {};
    bool empty = GetFileSizeEx( file, &size ) && !size.QuadPart;
    CloseHandle( file );
    if ( empty && DeleteFileW( path.c_str() ) ) LOG( "\"%s\": pick ended first, empty file removed", Utf8( path ).c_str() );
}

static DWORD WINAPI DialogThread( void *param )
{
    std::unique_ptr<Job> job( static_cast<Job *>( param ) );
    std::wstring path;
    bool picked = false;
    HRESULT hr = S_OK;
    switch ( job->answer )
    {
    case Answer::None: hr = ShowDialog( job->request, path, picked ); break;
    case Answer::Path:
        path = job->answerPath;
        picked = IsFilePath( path, job->request.save );
        if ( !picked ) LOG( "test answer \"%s\" is not a file on disk: dismissed", Utf8( path ).c_str() );
        break;
    case Answer::Cancel: break;
    case Answer::Fail: hr = E_FAIL; break;
    }
    bool created = false;
    if ( SUCCEEDED( hr ) && picked && job->request.save && job->op->IsStarted() ) hr = CreateIfMissing( path, created );
    TraceObject *result = SUCCEEDED( hr ) && picked ? CreatePickFileResult( path ) : nullptr;
    InterlockedExchange( &dialogOpen, 0 );   // before the handler runs, so it may pick again
    if ( !job->op->Complete( hr, result ) && created ) RemoveIfEmpty( path );   // cancelled meanwhile: no orphan file
    if ( result ) result->Release();
    job->op->Release();
    return 0;
}

void StartDialog( AsyncOp *op, DialogRequest request )
{
    auto job = std::make_unique<Job>( Job{ op, std::move( request ), Answer::None, {} } );
    AcquireSRWLockExclusive( &hookLock );
    job->answer = hookKind;
    job->answerPath = hookPath;
    hookKind = Answer::None;   // it answers the next pick only
    hookPath.clear();
    ReleaseSRWLockExclusive( &hookLock );
    if ( job->answer != Answer::None )
        LOG( "%s %u: answered by the test hook, no dialog", op->kind.c_str(), op->id );

    if ( InterlockedCompareExchange( &dialogOpen, 1, 0 ) )
    {
        LOG( "%s %u: a dialog is already open", op->kind.c_str(), op->id );
        op->Complete( E_ILLEGAL_METHOD_CALL, nullptr );
        return;
    }
    op->AddRef();
    HANDLE thread = CreateThread( nullptr, 0, DialogThread, job.get(), 0, nullptr );
    if ( thread )
    {
        job.release();
        CloseHandle( thread );
        return;
    }
    HRESULT hr = HRESULT_FROM_WIN32( GetLastError() );
    InterlockedExchange( &dialogOpen, 0 );
    op->Complete( hr, nullptr );
    op->Release();
}
