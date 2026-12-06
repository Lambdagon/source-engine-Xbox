#pragma once
#if !defined(PLATFORM_UWP)
#error This header is for the UWP platform target only.
#endif
#include <windows.h>
#include <appmodel.h>
#include <cstdlib>
#include <cwchar>

namespace SourceUwp
{
// Preserve native file flags while converting Source's UTF-8 paths to UTF-16.
inline HANDLE CreateFileUTF8(const char* path, DWORD access, DWORD sharing,
    DWORD disposition, DWORD attributesAndFlags)
{
    if (!path) { SetLastError(ERROR_INVALID_PARAMETER); return INVALID_HANDLE_VALUE; }
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, nullptr, 0);
    if (!count) return INVALID_HANDLE_VALUE;
    wchar_t* wide = static_cast<wchar_t*>(malloc(static_cast<size_t>(count) * sizeof(wchar_t)));
    if (!wide) { SetLastError(ERROR_NOT_ENOUGH_MEMORY); return INVALID_HANDLE_VALUE; }
    HANDLE file = INVALID_HANDLE_VALUE;
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, wide, count))
    {
        CREATEFILE2_EXTENDED_PARAMETERS parameters{};
        parameters.dwSize = sizeof(parameters);
        parameters.dwFileAttributes = attributesAndFlags & 0xffff;
        parameters.dwFileFlags = attributesAndFlags & 0xffff0000;
        file = CreateFile2(wide, access, sharing, disposition, &parameters);
    }
    DWORD error = GetLastError();
    free(wide);
    SetLastError(error);
    return file;
}

inline HMODULE LoadModuleUTF8(const char* name, bool alreadyLoaded)
{
    wchar_t wide[2048];
    if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, name, -1, wide, ARRAYSIZE(wide))) return nullptr;
    for (wchar_t* character = wide; *character; ++character) if (*character == L'/') *character = L'\\';
    if (alreadyLoaded) return GetModuleHandleW(wide);
    const wchar_t* relative = wide;
    if (wcslen(wide) > 1 && wide[1] == L':')
    {
        wchar_t package[2048];
        UINT32 count = ARRAYSIZE(package);
        LONG error = GetCurrentPackagePath(&count, package);
        if (error != ERROR_SUCCESS) { SetLastError(error); return nullptr; }
        size_t length = wcslen(package);
        if (_wcsnicmp(wide, package, length) || wide[length] != L'\\')
        {
            SetLastError(ERROR_ACCESS_DENIED);
            return nullptr;
        }
        relative += length + 1;
    }
    // LoadPackagedLibrary enforces the package dependency graph and rejects
    // external paths; module lookup must not search desktop PATH directories.
    return LoadPackagedLibrary(relative, 0);
}
}
