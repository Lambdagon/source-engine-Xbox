// Windows-only development helper: activate the registered UWP app, not its EXE.
#include <windows.h>
#include <shobjidl.h>
#include <stdio.h>
#include <string>
#pragma comment(lib, "ole32.lib")
int wmain(int argc, wchar_t** argv)
{
    if (argc < 2) { puts("Usage: ActivateApp.exe PackageFamilyName!App [activation arguments]"); return 2; }
    HRESULT result = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(result)) return 3;
    IApplicationActivationManager* manager = nullptr;
    result = CoCreateInstance(CLSID_ApplicationActivationManager, nullptr, CLSCTX_LOCAL_SERVER, IID_PPV_ARGS(&manager));
    DWORD pid = 0;
    std::wstring arguments;
    for (int i = 2; i < argc; ++i) { if (i > 2) arguments += L' '; arguments += argv[i]; }
    if (SUCCEEDED(result))
    {
        result = manager->ActivateApplication(argv[1], arguments.c_str(), AO_NONE, &pid);
        manager->Release();
    }
    if (FAILED(result)) { printf("Activation failed: 0x%08lX\n", static_cast<unsigned long>(result)); CoUninitialize(); return 1; }
    printf("UWP app PID: %lu\n", pid);
    CoUninitialize();
    return 0;
}
