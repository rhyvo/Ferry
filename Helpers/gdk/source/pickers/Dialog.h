/*
 * gdkpickers: the pick itself, handed to Wine's own common dialogs (GetOpenFileNameW / GetSaveFileNameW) on a thread
 * of its own, and the probe's test hook.
 *
 * Filters, default extension and the dialog flags are ported from BedrockOnLinux patches 0002 (the single-file open
 * dialog) and 0010 (the save dialog), Copyright (c) 2026 BedrockOnLinux contributors (MIT License; see
 * LICENSES/BedrockOnLinux-MIT.txt).
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version; see LICENSES/LGPL-2.1.txt.
 */

#ifndef GDKPICKERS_DIALOG_H
#define GDKPICKERS_DIALOG_H

#include "AsyncOp.h"

struct DialogRequest
{
    bool save = false;
    HWND owner = nullptr;
    std::wstring filter;            // "Name\0*.a;*.b\0..." (each part NUL-terminated; c_str() adds the final NUL)
    std::wstring fileName;          // save: the suggested name
    std::wstring defaultExtension;  // save: added to a name typed without one ("mcworld")
};

// FileTypeFilter as one "Supported files" entry (patch 0002), or every file when it is empty.
std::wstring OpenFilter( const std::vector<std::wstring> &extensions );
// One entry per FileTypeChoices name, in insertion order (patch 0010), or every file when there is none.
std::wstring SaveFilter( const std::vector<std::pair<std::wstring, std::vector<std::wstring>>> &choices );
// DefaultFileExtension, else the first choice's first extension, without "*" or "." (patch 0010).
std::wstring SaveExtension( const std::wstring &defaultExtension,
                            const std::vector<std::pair<std::wstring, std::vector<std::wstring>>> &choices );

// Shows the dialog on its own thread, starting in the macOS Downloads folder (through Z:), and ends `op` with a
// PickFileResult, a null result (dismissed) or the error. A save creates the picked file, empty, only when it does not
// exist. One dialog at a time: a pick while one is open ends with E_ILLEGAL_METHOD_CALL.
void StartDialog( AsyncOp *op, DialogRequest request );

#endif
