#pragma once
#include <windows.h>
namespace SourceUwp
{
inline void MemoryStatus(MEMORYSTATUS* output)
{
    MEMORYSTATUSEX status = {};
    status.dwLength = sizeof(status);
    ZeroMemory(output, sizeof(*output));
    output->dwLength = sizeof(*output);
    if (!GlobalMemoryStatusEx(&status)) return;
    output->dwMemoryLoad = status.dwMemoryLoad;
    output->dwTotalPhys = static_cast<SIZE_T>(status.ullTotalPhys);
    output->dwAvailPhys = static_cast<SIZE_T>(status.ullAvailPhys);
    output->dwTotalPageFile = static_cast<SIZE_T>(status.ullTotalPageFile);
    output->dwAvailPageFile = static_cast<SIZE_T>(status.ullAvailPageFile);
    output->dwTotalVirtual = static_cast<SIZE_T>(status.ullTotalVirtual);
    output->dwAvailVirtual = static_cast<SIZE_T>(status.ullAvailVirtual);
}
}
#define GlobalMemoryStatus SourceUwp::MemoryStatus
