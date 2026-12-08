// SDL owns the UWP CoreWindow and lifecycle; the original Source launcher owns
// the engine app-system graph and runs the normal HL2 client/server modules.
#include <windows.h>
#define SDL_MAIN_HANDLED
#include "SDL.h"
#include "SDL_main.h"
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.UI.Core.h>
#include <winrt/Windows.System.h>
#include <winrt/Windows.System.Profile.h>
#include <direct.h>
#include <cstdio>
#include <string>
#include "ContentSetup.h"

extern "C" __declspec(dllimport) int LauncherMain(HINSTANCE, HINSTANCE, LPSTR, int);
extern "C" __declspec(dllimport) void DeclareCurrentThreadIsMainThread();
static wchar_t faultPath[2048] = {};

static LONG RecordFault(EXCEPTION_POINTERS* exception)
{
    FILE* log = nullptr;
    if (!_wfopen_s(&log, faultPath, L"w") && log) {
        fprintf(log, "Exception %08lx at %p; access=%llu address=%llx\n",
            exception->ExceptionRecord->ExceptionCode, exception->ExceptionRecord->ExceptionAddress,
            exception->ExceptionRecord->ExceptionInformation[0], exception->ExceptionRecord->ExceptionInformation[1]);
        void* frames[48] = {};
        USHORT count = CaptureStackBackTrace(0, 48, frames, nullptr);
        for (USHORT index=0; index<count; ++index) {
            MEMORY_BASIC_INFORMATION region = {}; wchar_t module[2048] = {};
            VirtualQuery(frames[index], &region, sizeof(region));
            GetModuleFileNameW(static_cast<HMODULE>(region.AllocationBase), module, 2048);
            fprintf(log, "%p %ls + %llx\n", frames[index], module,
                static_cast<unsigned long long>(reinterpret_cast<uintptr_t>(frames[index]) - reinterpret_cast<uintptr_t>(region.AllocationBase)));
        }
        fclose(log);
    }
    return EXCEPTION_EXECUTE_HANDLER;
}

static int RunLauncher(char* arguments)
{
    __try { return LauncherMain(nullptr, nullptr, arguments, SW_SHOWDEFAULT); }
    __except(RecordFault(GetExceptionInformation())) { return 4; }
}

static int SourceMain(int, char**)
{
    try {
        // SDL runs the game callback on its WinRT game thread. tier0 was loaded
        // on the activation thread, before that callback existed.
        DeclareCurrentThreadIsMainThread();
        const auto package = winrt::Windows::ApplicationModel::Package::Current().InstalledLocation().Path();
        const auto local = winrt::Windows::Storage::ApplicationData::Current().LocalFolder().Path();
        swprintf_s(faultPath, L"%s\\source-fault.log", local.c_str());
        std::wstring game = std::wstring(local) + L"\\hl2";
        _wmkdir(game.c_str());
        _wchdir(local.c_str());
        // Keep configuration, console logs, saves and shader caches writable.
        const std::string root = winrt::to_string(package);
        const std::string mod = winrt::to_string(game);
        const std::string content = winrt::to_string(local) + "/content";
        const std::wstring contentDirectory = std::wstring(local) + L"\\content";
        _wmkdir(contentDirectory.c_str());
        _wmkdir((contentDirectory + L"\\hl2").c_str());
        _wmkdir((contentDirectory + L"\\platform").c_str());
        if (!EnsureGameContent(content)) return 0;
        FILE* file = nullptr;
        if (_wfopen_s(&file, (game + L"\\gameinfo.txt").c_str(), L"wb") || !file) return 2;
        fprintf(file, "\"GameInfo\" { game \"Half-Life 2\" title \"HALF-LIFE'\" type singleplayer_only FileSystem { SteamAppId 220 SearchPaths {\n");
        fprintf(file, "game+mod+mod_write+default_write_path \"|gameinfo_path|.\"\ngamebin \"%s/hl2/bin\"\n", root.c_str());
        // Source-matched shaders must win over retail VPK shader dictionaries.
        fprintf(file, "game \"%s/overrides\"\n", root.c_str());
        for (const char* archive : {"hl2_sound_vo_english", "hl2_pak", "hl2_textures", "hl2_sound_misc", "hl2_misc"})
            fprintf(file, "game+mod \"%s/hl2/%s.vpk\"\n", content.c_str(), archive);
        fprintf(file, "game+mod \"%s/hl2\"\nplatform \"%s/platform/platform_misc.vpk\"\nplatform \"%s/platform\"\n} } }\n",
            content.c_str(), content.c_str(), content.c_str());
        fclose(file);
        freopen_s(&file, (winrt::to_string(local) + "/source-stdout.log").c_str(), "w", stdout);
        freopen_s(&file, (winrt::to_string(local) + "/source-stderr.log").c_str(), "w", stderr);
        setvbuf(stdout, nullptr, _IONBF, 0); setvbuf(stderr, nullptr, _IONBF, 0);
        const std::string deviceFamily = winrt::to_string(winrt::Windows::System::Profile::AnalyticsInfo::VersionInfo().DeviceFamily());
        fprintf(stdout, "Source UWP platform: family=%s memory_used=%llu memory_limit=%llu bytes\n",
            deviceFamily.c_str(), static_cast<unsigned long long>(winrt::Windows::System::MemoryManager::AppMemoryUsage()),
            static_cast<unsigned long long>(winrt::Windows::System::MemoryManager::AppMemoryUsageLimit()));
        SDL_SetHint(SDL_HINT_OPENGL_ES_DRIVER, "1");
        SDL_SetHint("SDL_VIDEO_GL_DRIVER", "libGLESv2.dll");
        SDL_SetHint("SDL_VIDEO_EGL_DRIVER", "libEGL.dll");
        SDL_SetHint("SDL_WINRT_HANDLE_BACK_BUTTON", "1"); // Apparently this is why the back button wasnt workin LOL
        std::string extraArguments;
        if (FILE* extra = nullptr; !fopen_s(&extra, (winrt::to_string(local) + "\\launch_args.txt").c_str(), "rb") && extra) {
            char line[1024] = {};
            if (fgets(line, sizeof(line), extra)) extraArguments = line;
            fclose(extra);
            while (!extraArguments.empty() && (extraArguments.back() == '\n' || extraArguments.back() == '\r' || extraArguments.back() == ' '))
                extraArguments.pop_back();
            if (!extraArguments.empty()) fprintf(stdout, "Source UWP launch_args.txt: \"%s\"\n", extraArguments.c_str());
        }
        std::string size = " -w 1280 -h 720";
        try {
            if (const auto window = winrt::Windows::UI::Core::CoreWindow::GetForCurrentThread()) {
                const auto bounds = window.Bounds();
                if (bounds.Width >= 640 && bounds.Height >= 480)
                    size = " -w " + std::to_string(static_cast<int>(bounds.Width)) + " -h " + std::to_string(static_cast<int>(bounds.Height));
            }
        } catch (const winrt::hresult_error&) {}
        const std::string padded = " " + extraArguments + " ";
        for (const char* token : {" -w ", " -h ", " -width ", " -height "})
            if (padded.find(token) != std::string::npos) size.clear();
        fprintf(stdout, "Source UWP resolution arguments:%s\n", size.empty() ? " (from launch_args.txt)" : size.c_str());
        const char* materialQueueMode = deviceFamily == "Windows.Xbox" ? " +mat_queue_mode 2" : " +mat_queue_mode 0";
        const char* xboxRenderOptions = deviceFamily == "Windows.Xbox" ? " +cl_threaded_bone_setup 1 +r_threaded_renderables 1 +snd_async_fullyasync 1 +gl_bufmode 1 +mod_dynamicunloadtex 0 +mod_dynamicunloadtime 600 +sk_autoaim_mode 2 +hud_draw_fixed_reticle 1" : "";
        const bool useLegacyXboxUi = padded.find(" -xbox360ui ") != std::string::npos;
        const char* gameUiMode = useLegacyXboxUi ? " -xbox360ui" : " -gamepadui";
        std::string arguments = "-basedir \"" + root + "\" -game \"" + mod +
            "\" -defaultgamedir hl2" + gameUiMode + " -gl -dxlevel 95 -windowed" + size + " -novid -noassert -nomessagebox -nominidumps -condebug -insecure +developer 0" + materialQueueMode + xboxRenderOptions + " +cl_showfps 1 +sv_unlockedchapters 99 +uwp_controller_defaults +map_background background01 +hideconsole";
        if (!extraArguments.empty()) arguments += " " + extraArguments;
        return RunLauncher(&arguments[0]);
    } catch (const winrt::hresult_error& error) {
        OutputDebugStringW(error.message().c_str()); return 3;
    }
}

int WINAPI WinMain(HINSTANCE, HINSTANCE, LPSTR, int)
{
    return SDL_WinRTRunApp(SourceMain, nullptr);
}
