# This file is a part of media_kit (https://github.com/media-kit/media-kit).
#
# Copyright © 2021 & onwards, Hitesh Kumar Saini <saini123hitesh@gmail.com>.
# All rights reserved.
# Use of this source code is governed by MIT license that can be found in the LICENSE file.

cmake_minimum_required(VERSION 3.14)

# This option is read by the other packages which are part of package:media_kit.
option(MEDIA_KIT_LIBS_AVAILABLE "package:media_kit libraries are available." ON)

set(PROJECT_NAME "media_kit_libs_windows_video")
project(${PROJECT_NAME} LANGUAGES CXX)

# Deal with MSVC incompatiblity
add_compile_definitions(_DISABLE_CONSTEXPR_MUTEX_CONSTRUCTOR)

# ------------------------------------------------------------------------------
function(download_and_verify_sha256 url sha256 locationForArchive)
  # Check if the archive exists.
  if(EXISTS "${locationForArchive}")
    file(SHA256 "${locationForArchive}" ARCHIVE_SHA256)

    # If SHA-256 doesn't match, delete the archive to download again.
    if(NOT sha256 STREQUAL ARCHIVE_SHA256)
      file(REMOVE "${locationForArchive}")
      message(STATUS "SHA-256 mismatch. File deleted.")
    endif()
  endif()

  # Download the archive if it doesn't exist.
  if(NOT EXISTS "${locationForArchive}")
    message(STATUS "Downloading archive from ${url}...")
    file(DOWNLOAD "${url}" "${locationForArchive}" STATUS DOWNLOAD_STATUS)
    list(GET DOWNLOAD_STATUS 0 DOWNLOAD_CODE)
    list(GET DOWNLOAD_STATUS 1 DOWNLOAD_MESSAGE)
    if(NOT DOWNLOAD_CODE EQUAL 0)
      message(FATAL_ERROR "Unable to download ${url}: ${DOWNLOAD_MESSAGE}")
    endif()
    message(STATUS "Downloaded archive to ${locationForArchive}.")

    # Verify SHA-256 of the newly downloaded file.
    file(SHA256 "${locationForArchive}" ARCHIVE_SHA256)

    if(sha256 STREQUAL ARCHIVE_SHA256)
      message(STATUS "${locationForArchive} Verification successful.")
    else()
      message(FATAL_ERROR "${locationForArchive} SHA-256 verification failed.")
    endif()
  endif()
endfunction()

function(download_and_verify_md5 url md5 locationForArchive)
  if(EXISTS "${locationForArchive}")
    file(MD5 "${locationForArchive}" ARCHIVE_MD5)
    if(NOT md5 STREQUAL ARCHIVE_MD5)
      file(REMOVE "${locationForArchive}")
      message(STATUS "MD5 mismatch. File deleted.")
    endif()
  endif()

  if(NOT EXISTS "${locationForArchive}")
    message(STATUS "Downloading archive from ${url}...")
    file(DOWNLOAD "${url}" "${locationForArchive}" STATUS DOWNLOAD_STATUS)
    list(GET DOWNLOAD_STATUS 0 DOWNLOAD_CODE)
    list(GET DOWNLOAD_STATUS 1 DOWNLOAD_MESSAGE)
    if(NOT DOWNLOAD_CODE EQUAL 0)
      message(FATAL_ERROR "Unable to download ${url}: ${DOWNLOAD_MESSAGE}")
    endif()
    file(MD5 "${locationForArchive}" ARCHIVE_MD5)
    if(NOT md5 STREQUAL ARCHIVE_MD5)
      message(FATAL_ERROR "${locationForArchive} MD5 verification failed.")
    endif()
  endif()
endfunction()

function(check_directory_exists_and_not_empty dir result_var)
  # Check if the directory exists
  if(EXISTS "${dir}")
    # Check if the directory is not empty
    file(GLOB dir_contents "${dir}/*")

    if(dir_contents)
      set(${result_var} TRUE PARENT_SCOPE)
    else()
      set(${result_var} FALSE PARENT_SCOPE)
      message(STATUS "Directory ${dir} exists but is empty!")
    endif()
  else()
    set(${result_var} FALSE PARENT_SCOPE)
    message(STATUS "Directory ${dir} does not exist!")
  endif()
endfunction()

# Verify the selected native package before it is bundled. These strings are
# stable mpv diagnostics/options for the fixes Cove depends on; this is a
# package-integrity gate, not a substitute for runtime playback validation.
set(MPV_CORE_VERIFY_SCRIPT
  "${CMAKE_CURRENT_SOURCE_DIR}/verify_libmpv.cmake"
)

# libmpv archive containing the pre-built shared libraries & headers. This
# upstream core includes the Range, cancellation and hardware-frame fixes
# selected from mpv-Yaozhi's audited candidate stack.
set(LIBMPV "mpv-dev-x86_64-20260906-git-876ba7b283.7z")

# Download URL & SHA-256 hash of the libmpv archive.
set(LIBMPV_URL "https://github.com/zhongfly/mpv-winbuild/releases/download/2026-09-06-876ba7b283/${LIBMPV}")
set(LIBMPV_SHA256 "17df2d7f0fbfba88fc01f30a4b7c72716c874fa7313dc173d3f97efbf6dc079b")

# Download location of the libmpv archive.
set(LIBMPV_ARCHIVE "${CMAKE_BINARY_DIR}/${LIBMPV}")
set(LIBMPV_SRC "${CMAKE_BINARY_DIR}/libmpv-${LIBMPV_SHA256}")

download_and_verify_sha256(
  ${LIBMPV_URL}
  ${LIBMPV_SHA256}
  ${LIBMPV_ARCHIVE}
)

check_directory_exists_and_not_empty(${LIBMPV_SRC} LIBMPV_SRC_VALID)

# Extract the libmpv archive.
if(NOT LIBMPV_SRC_VALID)
  message(STATUS "Extracting ${LIBMPV}...")
  make_directory("${LIBMPV_SRC}")
  add_custom_target("${PROJECT_NAME}_LIBMPV_EXTRACT" ALL)
  add_custom_command(
    TARGET "${PROJECT_NAME}_LIBMPV_EXTRACT"
    POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E tar xzf "\"${LIBMPV_ARCHIVE}\""
    COMMAND xcopy "\"${LIBMPV_SRC}/include/mpv\"" "\"${LIBMPV_SRC}/mpv\"" /E /H /C /I
    COMMAND rmdir "\"${LIBMPV_SRC}/include\"" /S /Q
    COMMAND ren "\"${LIBMPV_SRC}/mpv\"" "\"include\""
    WORKING_DIRECTORY "${LIBMPV_SRC}"
  )
endif()

set(MPV_CORE_VERIFY_STAMP "${LIBMPV_SRC}/.cove-libmpv-verified")
add_custom_command(
  OUTPUT "${MPV_CORE_VERIFY_STAMP}"
  COMMAND "${CMAKE_COMMAND}"
    "-DMPV_DLL=${LIBMPV_SRC}/libmpv-2.dll"
    "-DMPV_IMPORT_LIBRARY=${LIBMPV_SRC}/libmpv.dll.a"
    -P "${MPV_CORE_VERIFY_SCRIPT}"
  COMMAND "${CMAKE_COMMAND}" -E touch "${MPV_CORE_VERIFY_STAMP}"
  DEPENDS
    "${LIBMPV_SRC}/libmpv-2.dll"
    "${LIBMPV_SRC}/libmpv.dll.a"
    "${MPV_CORE_VERIFY_SCRIPT}"
  VERBATIM
)
add_custom_target(
  "${PROJECT_NAME}_LIBMPV_VERIFY" ALL
  DEPENDS "${MPV_CORE_VERIFY_STAMP}"
)
if(TARGET "${PROJECT_NAME}_LIBMPV_EXTRACT")
  add_dependencies(
    "${PROJECT_NAME}_LIBMPV_VERIFY"
    "${PROJECT_NAME}_LIBMPV_EXTRACT"
  )
endif()

# ------------------------------------------------------------------------------

# ANGLE archive containing the pre-built shared libraries & headers.
set(ANGLE "ANGLE.7z")

# Download URL & MD5 hash of the ANGLE archive.
set(ANGLE_URL "https://github.com/alexmercerind/flutter-windows-ANGLE-OpenGL-ES/releases/download/v1.0.1/ANGLE.7z")
set(ANGLE_MD5 "e866f13e8d552348058afaafe869b1ed")

# Download location of the ANGLE archive.
set(ANGLE_ARCHIVE "${CMAKE_BINARY_DIR}/${ANGLE}")
set(ANGLE_SRC "${CMAKE_BINARY_DIR}/ANGLE")

download_and_verify_md5(
  ${ANGLE_URL}
  ${ANGLE_MD5}
  ${ANGLE_ARCHIVE}
)

check_directory_exists_and_not_empty(${ANGLE_SRC} ANGLE_SRC_VALID)

# Extract the ANGLE archive.
if(NOT ANGLE_SRC_VALID)
  message(STATUS "Extracting ${ANGLE}...")
  make_directory("${ANGLE_SRC}")
  add_custom_target("${PROJECT_NAME}_ANGLE_EXTRACT" ALL)
  add_custom_command(
    TARGET "${PROJECT_NAME}_ANGLE_EXTRACT"
    POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E tar xzf "\"${ANGLE_ARCHIVE}\""
    WORKING_DIRECTORY "${ANGLE_SRC}"
  )
endif()

# ------------------------------------------------------------------------------
set(PLUGIN_NAME "media_kit_libs_windows_video_plugin")

add_library(
  ${PLUGIN_NAME} SHARED
  "include/media_kit_libs_windows_video/media_kit_libs_windows_video_plugin_c_api.h"
  "media_kit_libs_windows_video_plugin_c_api.cpp"
)

apply_standard_settings(${PLUGIN_NAME})

set_target_properties(
  ${PLUGIN_NAME}
  PROPERTIES
  CXX_VISIBILITY_PRESET
  hidden
)
target_compile_definitions(
  ${PLUGIN_NAME}
  PRIVATE
  FLUTTER_PLUGIN_IMPL
)

target_include_directories(
  ${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include"
)
target_link_libraries(
  ${PLUGIN_NAME}
  PRIVATE
  flutter
  flutter_wrapper_plugin
)
add_dependencies(${PLUGIN_NAME} "${PROJECT_NAME}_LIBMPV_VERIFY")
add_custom_target(cove_mpv_sdk
  COMMAND "${CMAKE_COMMAND}" -E copy_directory
    "${LIBMPV_SRC}/include" "${CMAKE_BINARY_DIR}/libmpv/include"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    "${LIBMPV_SRC}/libmpv.dll.a" "${CMAKE_BINARY_DIR}/libmpv/libmpv.dll.a"
  VERBATIM
)
add_dependencies(cove_mpv_sdk "${PROJECT_NAME}_LIBMPV_VERIFY")
if(TARGET "${PROJECT_NAME}_ANGLE_EXTRACT")
  add_dependencies(cove_mpv_sdk "${PROJECT_NAME}_ANGLE_EXTRACT")
endif()

set(
  media_kit_libs_windows_video_bundled_libraries
  "${LIBMPV_SRC}/libmpv-2.dll"
  "${ANGLE_SRC}/d3dcompiler_47.dll"
  "${ANGLE_SRC}/libEGL.dll"
  "${ANGLE_SRC}/libGLESv2.dll"
  "${ANGLE_SRC}/vk_swiftshader.dll"
  "${ANGLE_SRC}/vulkan-1.dll"
  "${ANGLE_SRC}/zlib.dll"
  PARENT_SCOPE
)
