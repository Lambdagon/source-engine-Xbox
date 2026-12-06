#if defined(PLATFORM_UWP)
#include <mutex>
#include "tier0/uwp_host.h"
namespace
{
std::mutex hostMutex;
SourceUwpHostServices host{};
SourceUwpHostServices Snapshot()
{
    std::lock_guard<std::mutex> lock(hostMutex);
    return host;
}
}
bool UwpSetHostServices(const SourceUwpHostServices* services)
{
    if (services && (services->size != sizeof(*services) || !services->window ||
        !services->windowState || !services->pumpEvents || !services->requestSize)) return false;
    std::lock_guard<std::mutex> lock(hostMutex);
    host = services ? *services : SourceUwpHostServices{};
    return true;
}
void* UwpGetHostWindow() { auto value = Snapshot(); return value.window ? value.window(value.context) : nullptr; }
bool UwpPumpHostEvents() { auto value = Snapshot(); return value.pumpEvents && value.pumpEvents(value.context); }
SourceUwpWindowState UwpGetHostWindowState()
{
    auto value = Snapshot();
    return value.windowState ? value.windowState(value.context) : SourceUwpWindowState{};
}
bool UwpRequestHostWindowSize(int width, int height)
{
    auto value = Snapshot();
    return width > 0 && height > 0 && value.requestSize && value.requestSize(value.context, width, height);
}
#endif
