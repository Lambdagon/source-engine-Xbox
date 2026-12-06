// UWP diagnostics have no desktop modal dialog or HWND owner.
#include "tier0/icommandline.h"
static volatile LONG uwpAssertsDisabled = 0;
DBG_INTERFACE bool AreAllAssertsDisabled()
{
    return InterlockedCompareExchange(&uwpAssertsDisabled, 0, 0) != 0;
}
DBG_INTERFACE void SetAllAssertsDisabled(bool disabled)
{
    InterlockedExchange(&uwpAssertsDisabled, disabled ? 1 : 0);
}
DBG_INTERFACE bool ShouldUseNewAssertDialog() { return true; }
DBG_INTERFACE bool DoNewAssertDialog(const tchar* file, int line, const tchar* expression)
{
    if (AreAllAssertsDisabled() || CommandLine()->HasParm("-noassert")) return false;
    Warning("Source UWP assertion: %s(%d): %s\n", file, line, expression);
    return Plat_IsInDebugSession();
}
#if defined(USE_SDL)
static SDL_Window* uwpAssertParent = nullptr;
DBG_INTERFACE void SetAssertDialogParent(SDL_Window* window) { uwpAssertParent = window; }
DBG_INTERFACE SDL_Window* GetAssertDialogParent() { return uwpAssertParent; }
#endif
