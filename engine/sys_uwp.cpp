// CoreWindow implementation of Source's game/window interface. The WinRT host
// owns window creation, event dispatch, visibility, and application lifetime.
#include "igame.h"
#include "iengine.h"
#include "keys.h"
#include "inputsystem/iinputsystem.h"
#include "tier3/tier3.h"
#include "tier0/uwp_host.h"
#include "tier0/dbg.h"
#include "VGuiMatSurface/IMatSystemSurface.h"
#if defined(USE_SDL)
#include "SDL.h"
#include "appframework/ilaunchermgr.h"
#endif

class CUwpGame final : public IGame
{
public:
    bool Init(void*) override
    {
#if defined(USE_SDL)
        return g_pLauncherMgr != nullptr;
#else
        return UwpGetHostWindow() != nullptr;
#endif
    }
    bool Shutdown() override { InputDetachFromGameWindow(); m_window = nullptr; return true; }
    bool CreateGameWindow() override
    {
#if defined(USE_SDL)
        if (!g_pLauncherMgr || !g_pLauncherMgr->CreateGameWindow("Half-Life 2", true, 0, 0)) return false;
        m_window = g_pLauncherMgr->GetWindowRef();
        Msg("Source UWP: SDL game window %p\n", m_window);
#else
        m_window = UwpGetHostWindow();
#endif
        if (!m_window) { Warning("Source UWP: no CoreWindow host registered\n"); return false; }
#if defined(USE_SDL)
        Msg("Source UWP: window flags=%x\n", SDL_GetWindowFlags(static_cast<SDL_Window*>(m_window)));
#endif
        return InputAttachToGameWindow();
    }
    void DestroyGameWindow() override { InputDetachFromGameWindow(); m_window = nullptr; }
    void SetGameWindow(void* window) override
    {
#if defined(USE_SDL)
        if (g_pLauncherMgr && window == g_pLauncherMgr->GetWindowRef()) m_window = window;
#else
        if (window == UwpGetHostWindow()) m_window = window;
#endif
        else Warning("Source UWP: external editor windows are unsupported\n");
    }
    bool InputAttachToGameWindow() override
    {
        if (!m_window || !g_pInputSystem) return false;
        g_pInputSystem->AttachToWindow(m_window);
        g_pInputSystem->EnableInput(true);
        g_pInputSystem->EnableMessagePump(false);
        if (g_pMatSystemSurface) {
            g_pMatSystemSurface->AttachToWindow(m_window, true);
            g_pMatSystemSurface->EnableWindowsMessages(true);
        }
        return true;
    }
    void InputDetachFromGameWindow() override
    {
        if (g_pMatSystemSurface) g_pMatSystemSurface->AttachToWindow(nullptr);
        if (g_pInputSystem) { g_pInputSystem->EnableInput(false); g_pInputSystem->DetachFromWindow(); }
    }
    void PlayStartupVideos() override
    {
        // UWP bring-up launches with -novid. Do not enter the desktop movie player.
    }
    void* GetMainWindow() override { return m_window; }
    void* GetMainDeviceWindow() override { return m_window; }
    void** GetMainWindowAddress() override { return &m_window; }
    void GetDesktopInfo(int& width, int& height, int& refreshRate) override
    {
        auto state = WindowState();
        width = state.width; height = state.height; refreshRate = state.refreshRate;
    }
    void SetWindowXY(int, int) override { /* CoreWindow placement belongs to the OS. */ }
    void SetWindowSize(int width, int height) override
    {
#if defined(USE_SDL)
        if (m_window) SDL_SetWindowSize(static_cast<SDL_Window*>(m_window), width, height);
#else
        UwpRequestHostWindowSize(width, height);
#endif
    }
    void GetWindowRect(int* x, int* y, int* width, int* height) override
    {
        auto state = WindowState();
        if (x) *x = 0;
        if (y) *y = 0;
        if (width) *width = state.width;
        if (height) *height = state.height;
    }
    bool IsActiveApp() override
    {
        auto state = WindowState();
        return state.visible && state.active;
    }
    void DispatchAllStoredGameMessages() override
    {
        if (!g_pInputSystem) return;
        const InputEvent_t* events = g_pInputSystem->GetEventData();
        for (int index = 0; index < g_pInputSystem->GetEventCount(); ++index)
        {
            const auto& event = events[index];
            switch (event.m_nType)
            {
            case IE_ButtonPressed: case IE_ButtonReleased: case IE_ButtonDoubleClicked:
                Key_Event(event);
                break;
            case IE_Quit:
                if (eng) eng->SetQuitting(IEngine::QUIT_TODESKTOP);
                break;
            default:
                if (g_pMatSystemSurface) g_pMatSystemSurface->HandleInputEvent(event);
                break;
            }
        }
    }
private:
    SourceUwpWindowState WindowState()
    {
#if defined(USE_SDL)
        SourceUwpWindowState state = {};
        SDL_DisplayMode mode = {};
        if (SDL_GetCurrentDisplayMode(0, &mode) == 0) {
            state.width = mode.w; state.height = mode.h; state.refreshRate = mode.refresh_rate;
        }
        if (m_window) {
            auto window = static_cast<SDL_Window*>(m_window);
            SDL_GetWindowSize(window, &state.width, &state.height);
            Uint32 flags = SDL_GetWindowFlags(window);
            state.visible = (flags & SDL_WINDOW_SHOWN) != 0;
            state.active = (flags & SDL_WINDOW_INPUT_FOCUS) != 0;
        }
        return state;
#else
        return UwpGetHostWindowState();
#endif
    }
    void* m_window = nullptr;
};
static CUwpGame uwpGame;
IGame* game = &uwpGame;
int g_iVCRPlaybackSleepInterval = 0;
bool g_bVCRSingleStep = false;
void VCR_EnterPausedState() { Warning("Source UWP was built with NO_VCR\n"); }
