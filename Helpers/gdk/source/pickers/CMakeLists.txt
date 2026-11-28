# ------------------------------------------------------------
# gdkpickers: the WinRT file pickers, found by combase through the registry
# ------------------------------------------------------------

add_library(gdkpickers SHARED
        main.cpp
        Trace.cpp
        AsyncOp.cpp
        Dialog.cpp
        OpenPicker.cpp
        SavePicker.cpp
        gdkpickers.def )

set_target_properties(gdkpickers PROPERTIES
        PREFIX ""
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin" )

# WindowsCreateString and friends live in combase, reached through its apiset; the dialogs are Wine's comdlg32 (and its newer
# dialog through ole32/shell32 when Ferry's Explorer file dialogs setting is off).
target_link_libraries(gdkpickers PRIVATE
        api-ms-win-core-winrt-string-l1-1-0
        ole32
        shell32
        uuid
        comdlg32
        user32 )

target_compile_features(gdkpickers PRIVATE
        cxx_std_23 )
