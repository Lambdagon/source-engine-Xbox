#pragma once
#include <stddef.h>

// POD ABI shared by the WinRT executable and Source DLLs. No legacy Source
// headers or WinRT templates cross this boundary. Register on the UI thread;
// unregister after engine shutdown, before destroying the host context.
struct SourceUwpWindowState
{
    int width, height, visible, active, refreshRate;
};
struct SourceUwpHostServices
{
    size_t size;
    void* context;
    void* (*window)(void*);
    bool (*pumpEvents)(void*);
    SourceUwpWindowState (*windowState)(void*);
    bool (*requestSize)(void*, int, int);
};
#if defined(TIER0_DLL_EXPORT)
#define SOURCE_UWP_HOST_API extern "C" __declspec(dllexport)
#else
#define SOURCE_UWP_HOST_API extern "C" __declspec(dllimport)
#endif
SOURCE_UWP_HOST_API bool UwpSetHostServices(const SourceUwpHostServices* services);
SOURCE_UWP_HOST_API void* UwpGetHostWindow();
SOURCE_UWP_HOST_API bool UwpPumpHostEvents();
SOURCE_UWP_HOST_API SourceUwpWindowState UwpGetHostWindowState();
SOURCE_UWP_HOST_API bool UwpRequestHostWindowSize(int width, int height);
