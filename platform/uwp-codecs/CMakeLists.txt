cmake_minimum_required(VERSION 3.20)
project(SourceUwpCodecs LANGUAGES C)
get_filename_component(SOURCE_ROOT "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
set(JPEG_SOURCE "${SOURCE_ROOT}/dependencies/jpeg-8d" CACHE PATH "Official IJG JPEG 8d source")
if(NOT EXISTS "${JPEG_SOURCE}/jpeglib.h")
  message(FATAL_ERROR "Run build-xbox.cmd to download JPEG, or set JPEG_SOURCE.")
endif()
set(CMAKE_MSVC_RUNTIME_LIBRARY MultiThreadedDLL)
add_compile_definitions(WINAPI_FAMILY=WINAPI_FAMILY_APP _CRT_SECURE_NO_WARNINGS)
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${SOURCE_ROOT}/build/uwp-engine-gles/bin")

function(codec name directory)
  set(files ${ARGN})
  list(TRANSFORM files PREPEND "${directory}/")
  add_library(${name} STATIC ${files})
  target_include_directories(${name} PRIVATE "${directory}" "${CMAKE_CURRENT_BINARY_DIR}")
endfunction()
codec(ZLIB "${SOURCE_ROOT}/thirdparty/zlib"
  adler32.c compress.c crc32.c deflate.c gzclose.c gzlib.c gzread.c gzwrite.c
  infback.c inffast.c inflate.c inftrees.c trees.c uncompr.c zutil.c)
codec(BZ2 "${SOURCE_ROOT}/utils/bzip2"
  blocksort.c huffman.c crctable.c randtable.c compress.c decompress.c bzlib.c)
configure_file("${JPEG_SOURCE}/jconfig.vc" "${CMAKE_CURRENT_BINARY_DIR}/jconfig.h" COPYONLY)
codec(JPEG "${JPEG_SOURCE}"
  jmemnobs.c jaricom.c jcapimin.c jcapistd.c jcarith.c jccoefct.c jccolor.c
  jcdctmgr.c jchuff.c jcinit.c jcmainct.c jcmarker.c jcmaster.c jcomapi.c jcparam.c
  jcprepct.c jcsample.c jctrans.c jdapimin.c jdapistd.c jdarith.c jdatadst.c jdatasrc.c
  jdcoefct.c jdcolor.c jddctmgr.c jdhuff.c jdinput.c jdmainct.c jdmarker.c jdmaster.c
  jdmerge.c jdpostct.c jdsample.c jdtrans.c jerror.c jfdctflt.c jfdctfst.c jfdctint.c
  jidctflt.c jidctfst.c jidctint.c jquant1.c jquant2.c jutils.c jmemmgr.c)
configure_file("${SOURCE_ROOT}/thirdparty/libpng/scripts/pnglibconf.h.prebuilt"
  "${CMAKE_CURRENT_BINARY_DIR}/pnglibconf.h" COPYONLY)
codec(PNG "${SOURCE_ROOT}/thirdparty/libpng"
  png.c pngerror.c pngget.c pngmem.c pngpread.c pngread.c pngrio.c pngrtran.c
  pngrutil.c pngset.c pngtrans.c pngwio.c pngwrite.c pngwtran.c pngwutil.c)
target_include_directories(PNG PRIVATE "${SOURCE_ROOT}/thirdparty/zlib")
