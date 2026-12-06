#pragma once
#include <windows.h>
#include <process.h>
#include <cstdlib>

namespace SourceUwp
{
struct ThreadStart
{
    DWORD (WINAPI *function)(void*);
    void* argument;
    static unsigned __stdcall Run(void* pointer)
    {
        ThreadStart call = *static_cast<ThreadStart*>(pointer);
        free(pointer);
        return static_cast<unsigned>(call.function(call.argument));
    }
};
template<class ThreadId>
inline void* CreateCrtThread(void* attributes, size_t stackSize, DWORD (WINAPI *function)(void*),
                             void* argument, unsigned flags, ThreadId* threadId)
{
    auto* start = static_cast<ThreadStart*>(malloc(sizeof(ThreadStart)));
    if (!start) { SetLastError(ERROR_NOT_ENOUGH_MEMORY); return nullptr; }
    start->function = function;
    start->argument = argument;
    unsigned id = 0;
    uintptr_t handle = _beginthreadex(attributes, static_cast<unsigned>(stackSize), &ThreadStart::Run, start, flags, &id);
    if (!handle) free(start);
    if (threadId) *threadId = static_cast<ThreadId>(id);
    return reinterpret_cast<void*>(handle);
}
}
