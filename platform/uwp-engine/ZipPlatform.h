#pragma once
#include "tier0/uwp_platform.h"

namespace SourceUwp
{
inline HANDLE CreateZipFile(const char* path, DWORD access, DWORD sharing, LPSECURITY_ATTRIBUTES attributes,
                            DWORD disposition, DWORD flags, HANDLE templateFile)
{
    if (attributes || templateFile) { SetLastError(ERROR_NOT_SUPPORTED); return INVALID_HANDLE_VALUE; }
    return CreateFileUTF8(path, access, sharing, disposition, flags);
}
inline DWORD ZipFileSize(HANDLE file, DWORD* high)
{
    LARGE_INTEGER size;
    if (!GetFileSizeEx(file, &size)) return INVALID_FILE_SIZE;
    if (high) *high = size.HighPart;
    SetLastError(ERROR_SUCCESS);
    return size.LowPart;
}
inline BOOL FileTimeToDos(const FILETIME* file, WORD* date, WORD* time)
{
    SYSTEMTIME value;
    if (!FileTimeToSystemTime(file, &value)) return FALSE;
    if (value.wYear < 1980 || value.wYear > 2107) { SetLastError(ERROR_INVALID_PARAMETER); return FALSE; }
    *date = static_cast<WORD>(((value.wYear - 1980) << 9) | (value.wMonth << 5) | value.wDay);
    *time = static_cast<WORD>((value.wHour << 11) | (value.wMinute << 5) | (value.wSecond / 2));
    return TRUE;
}
inline BOOL DosToFileTime(WORD date, WORD time, FILETIME* file)
{
    SYSTEMTIME value = {};
    value.wYear = 1980 + (date >> 9); value.wMonth = (date >> 5) & 15; value.wDay = date & 31;
    value.wHour = time >> 11; value.wMinute = (time >> 5) & 63; value.wSecond = (time & 31) * 2;
    return SystemTimeToFileTime(&value, file);
}
}
#define CreateFile SourceUwp::CreateZipFile
#define CreateFileA SourceUwp::CreateZipFile
#define GetFileSize SourceUwp::ZipFileSize
#define FileTimeToDosDateTime SourceUwp::FileTimeToDos
#define DosDateTimeToFileTime SourceUwp::DosToFileTime
