#define COBJMACROS
#define CINTERFACE
#include <windows.h>
#include <d3d11.h>
#include <d3d10_1.h>
#include <stdio.h>
#include <string.h>

#define say(...) (printf(__VA_ARGS__), fflush(stdout))

typedef HRESULT (WINAPI *D3D11Create)(IDXGIAdapter *, D3D_DRIVER_TYPE, HMODULE, UINT, const D3D_FEATURE_LEVEL *, UINT,
                                      UINT, ID3D11Device **, D3D_FEATURE_LEVEL *, ID3D11DeviceContext **);
typedef HRESULT (WINAPI *D3D11CreateChain)(IDXGIAdapter *, D3D_DRIVER_TYPE, HMODULE, UINT, const D3D_FEATURE_LEVEL *, UINT,
                                           UINT, const DXGI_SWAP_CHAIN_DESC *, IDXGISwapChain **, ID3D11Device **,
                                           D3D_FEATURE_LEVEL *, ID3D11DeviceContext **);
typedef HRESULT (WINAPI *D3D10Create1)(IDXGIAdapter *, D3D10_DRIVER_TYPE, HMODULE, UINT, D3D10_FEATURE_LEVEL1, UINT,
                                       ID3D10Device1 **);
typedef BOOL (WINAPI *SetDirs)(DWORD);

static void device11(void) {
    D3D11Create d3d11 = (D3D11Create)(void *)GetProcAddress(LoadLibraryA("d3d11.dll"), "D3D11CreateDevice");
    ID3D11Device *device = NULL;
    D3D_FEATURE_LEVEL level = 0;
    HRESULT hr = d3d11 ? d3d11(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &device, &level, NULL) : E_FAIL;
    say("D3D11CreateDevice hr=0x%08lx level=0x%x\n", (unsigned long)hr, (unsigned)level);
    if (device) ID3D11Device_Release(device);
}

static void device10(void) {
    D3D10Create1 d3d10 = (D3D10Create1)(void *)GetProcAddress(LoadLibraryA("d3d10_1.dll"), "D3D10CreateDevice1");
    ID3D10Device1 *device1 = NULL;
    HRESULT hr = d3d10 ? d3d10(NULL, D3D10_DRIVER_TYPE_HARDWARE, NULL, 0, D3D10_FEATURE_LEVEL_9_3, D3D10_1_SDK_VERSION, &device1) : E_FAIL;
    say("D3D10CreateDevice1 hr=0x%08lx\n", (unsigned long)hr);
    if (device1) ID3D10Device1_Release(device1);
}

static void present(void) {
    HWND window = CreateWindowA("STATIC", "devicetest", WS_OVERLAPPEDWINDOW, 0, 0, 64, 64, 0, 0, 0, 0);
    D3D11CreateChain create = (D3D11CreateChain)(void *)GetProcAddress(LoadLibraryA("d3d11.dll"), "D3D11CreateDeviceAndSwapChain");
    DXGI_SWAP_CHAIN_DESC desc = {0};
    desc.BufferDesc.Width = 64;
    desc.BufferDesc.Height = 64;
    desc.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.BufferCount = 1;
    desc.OutputWindow = window;
    desc.Windowed = TRUE;
    IDXGISwapChain *chain = NULL;
    ID3D11Device *device = NULL;
    D3D_FEATURE_LEVEL level = 0;
    HRESULT hr = create ? create(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &desc, &chain, &device,
                                 &level, NULL) : E_FAIL;
    say("D3D11CreateDeviceAndSwapChain hr=0x%08lx level=0x%x\n", (unsigned long)hr, (unsigned)level);
    HRESULT shown = S_OK;
    for (int i = 0; chain && i < 30 && SUCCEEDED(shown); i++) shown = IDXGISwapChain_Present(chain, 0, 0);
    if (chain) say("Present hr=0x%08lx\n", (unsigned long)shown);
    if (chain) IDXGISwapChain_Release(chain);
    if (device) ID3D11Device_Release(device);
    DestroyWindow(window);
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOFBF, 4096);
    const char *mode = argc > 1 ? argv[1] : "";
    if (!strcmp(mode, "present")) {
        present();
    } else if (!strcmp(mode, "system32")) {
        SetDirs set = (SetDirs)(void *)GetProcAddress(GetModuleHandleA("kernel32.dll"), "SetDefaultDllDirectories");
        say("SetDefaultDllDirectories(SYSTEM32) %s\n", set && set(LOAD_LIBRARY_SEARCH_SYSTEM32) ? "ok" : "failed");
        device10();
        device11();
    } else {
        device11();
        device10();
    }
    say("DONE\n");
    return 0;
}
