// Preserve the exception-wrapper contract without loading desktop DbgHelp.
// The UWP OS owns unhandled crash reporting. An explicitly registered callback
// can consume exception context from these wrappers; no dump file is fabricated.
#include <cstdlib>
#include <cstring>
static char uwpDumpPrefix[512]{};
static char uwpDumpComment[2048]{};
static void UwpDefaultDump(unsigned int code, _EXCEPTION_POINTERS*, const char* suffix)
{
    Warning("UWP exception %08x prefix=%s suffix=%s comment=%s; OS crash reporting owns dump capture\n",
        code, uwpDumpPrefix, suffix ? suffix : "", uwpDumpComment);
}
static FnMiniDump uwpDumpFunction = UwpDefaultDump;
FnMiniDump SetMiniDumpFunction(FnMiniDump function)
{
    FnMiniDump previous = uwpDumpFunction;
    uwpDumpFunction = function ? function : UwpDefaultDump;
    return previous;
}
void InternalWriteMiniDumpUsingExceptionInfo(unsigned int code, _EXCEPTION_POINTERS* info, const char* suffix)
{
    uwpDumpFunction(code, info, suffix);
}
void SetMinidumpFilenamePrefix(const char* prefix)
{
    strncpy_s(uwpDumpPrefix, prefix ? prefix : "", _TRUNCATE);
}
void SetMinidumpComment(const char* comment)
{
    strncpy_s(uwpDumpComment, comment ? comment : "", _TRUNCATE);
}
void WriteMiniDump(const char* suffix) { InternalWriteMiniDumpUsingExceptionInfo(0, nullptr, suffix); }
static int UwpExceptionFilter(unsigned int code, _EXCEPTION_POINTERS* info, ECatchAndWriteMinidumpAction action)
{
    InternalWriteMiniDumpUsingExceptionInfo(code, info, nullptr);
    return action == k_ECatchAndWriteMiniDumpReThrow ? EXCEPTION_CONTINUE_SEARCH : EXCEPTION_EXECUTE_HANDLER;
}
void CatchAndWriteMiniDumpEx(FnWMain function, int argc, tchar* argv[], ECatchAndWriteMinidumpAction action)
{
    __try { function(argc, argv); }
    __except(UwpExceptionFilter(GetExceptionCode(), GetExceptionInformation(), action))
    { if (action == k_ECatchAndWriteMiniDumpAbort) abort(); }
}
int CatchAndWriteMiniDumpExReturnsInt(FnWMainIntRet function, int argc, tchar* argv[], ECatchAndWriteMinidumpAction action)
{
    __try { return function(argc, argv); }
    __except(UwpExceptionFilter(GetExceptionCode(), GetExceptionInformation(), action))
    { if (action == k_ECatchAndWriteMiniDumpAbort) abort(); }
    return 0;
}
void CatchAndWriteMiniDumpExForVoidPtrFn(FnVoidPtrFn function, void* argument, ECatchAndWriteMinidumpAction action)
{
    __try { function(argument); }
    __except(UwpExceptionFilter(GetExceptionCode(), GetExceptionInformation(), action))
    { if (action == k_ECatchAndWriteMiniDumpAbort) abort(); }
}
void CatchAndWriteMiniDump(FnWMain function, int argc, tchar* argv[])
{
    CatchAndWriteMiniDumpEx(function, argc, argv, k_ECatchAndWriteMiniDumpAbort);
}
void CatchAndWriteMiniDumpForVoidPtrFn(FnVoidPtrFn function, void* argument, bool exitQuietly)
{
    CatchAndWriteMiniDumpExForVoidPtrFn(function, argument,
        exitQuietly ? k_ECatchAndWriteMiniDumpAbort : k_ECatchAndWriteMiniDumpReThrow);
}
void MinidumpSetUnhandledExceptionFunction(FnMiniDump function)
{
    SetMiniDumpFunction(function);
    Warning("UWP: minidump callback applies to explicit Source wrappers; unhandled reporting is owned by the OS\n");
}
void EnableCrashingOnCrashes()
{
    // The desktop kernel-callback exception policy is inapplicable to CoreWindow.
}
