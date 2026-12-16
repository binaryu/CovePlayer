#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

: "${WINBUILD_DIR:?WINBUILD_DIR is required}"
: "${YAOZHI_SOURCE_DIR:?YAOZHI_SOURCE_DIR is required}"
: "${MPV_COMMIT:?MPV_COMMIT is required}"
: "${FFMPEG_COMMIT:?FFMPEG_COMMIT is required}"
: "${SDL2_COMMIT:?SDL2_COMMIT is required}"
: "${OUTPUT_DIR:?OUTPUT_DIR is required}"
: "${SUBTITLE_CACHE_CANDIDATE:=0}"
: "${GRAPHICS_SPATIAL_CANDIDATE:=0}"

winbuild_cmake="${WINBUILD_DIR}/mpv-winbuild-cmake"
packages="${winbuild_cmake}/packages"
patch_source="${YAOZHI_SOURCE_DIR}/build/core-candidate"

test -d "${winbuild_cmake}"
test -d "${patch_source}"
mkdir -p "${OUTPUT_DIR}"

# The output directory belongs to this candidate build. Remove only files
# produced below so a failed or differently configured rerun cannot expose an
# older candidate as a fresh artifact.
rm -rf "${OUTPUT_DIR}/include"
rm -f \
  "${OUTPUT_DIR}/libmpv-2.dll" \
  "${OUTPUT_DIR}/libmpv.dll.a" \
  "${OUTPUT_DIR}/libmpv.dll.a.symbols" \
  "${OUTPUT_DIR}/libmpv-2.strings" \
  "${OUTPUT_DIR}/BUILD_MANIFEST.txt"

# The package directory is not part of the source checkout and may be reused
# by local builds. Remove only the generated patch names so an ordinary
# candidate can never inherit the optional subtitle-cache patches.
rm -f \
  "${packages}/mpv-9900-secondary-sub-scale.patch" \
  "${packages}/mpv-9901-curl-request-start-race.patch" \
  "${packages}/mpv-9902-curl-range-validation.patch" \
  "${packages}/mpv-9903-curl-compression-bounds.patch" \
  "${packages}/mpv-9904-demux-interrupt-discarded-read.patch" \
  "${packages}/mpv-9905-vo-frame-refs.patch" \
  "${packages}/mpv-9906-hwdec-surface-pool.patch" \
  "${packages}/mpv-9907-spdif-reset.patch" \
  "${packages}/mpv-9910-subtitle-cache.patch" \
  "${packages}/mpv-9911-subtitle-cache-enable.patch" \
  "${packages}/mpv-9912-subtitle-cache-disc.diff" \
  "${packages}/mpv-9912-subtitle-cache-core.diff" \
  "${packages}/mpv-9913-subtitle-cache-disc.patch" \
  "${packages}/mpv-9920-image-subs-colorspace.patch" \
  "${packages}/mpv-9921-wasapi-height-layouts.patch" \
  "${packages}/mpv-9922-hdr-vivid-metadata.patch" \
  "${packages}/mpv-9923-sdl-spatial-layouts.patch" \
  "${packages}/ffmpeg-8800-truehd-mat-padding.patch" \
  "${packages}/ffmpeg-8810-native-channel-layout.patch" \
  "${packages}/sdl2-9000-spatial-speaker-mask.patch" \
  "${packages}/sdl2-9001-spatial-channel-counts.patch"

copy_patch() {
  local source="$1"
  local destination="$2"
  test -f "${patch_source}/${source}"
  cp "${patch_source}/${source}" "${packages}/${destination}"
}

copy_subtitle_patch() {
  local source="$1"
  local destination="$2"
  test -f "${YAOZHI_SOURCE_DIR}/patches/${source}"
  cp "${YAOZHI_SOURCE_DIR}/patches/${source}" "${packages}/${destination}"
}

copy_local_patch() {
  local source="$1"
  local destination="$2"
  test -f "${script_dir}/${source}"
  cp "${script_dir}/${source}" "${packages}/${destination}"
}

# Keep the order explicit. The VO frame-reference patch is a prerequisite of
# the hardware-decoder surface-pool patch and must not be left to glob order.
copy_patch main-9900-secondary-sub-scale.patch mpv-9900-secondary-sub-scale.patch
copy_patch main-9901-curl-request-start-race.patch mpv-9901-curl-request-start-race.patch
copy_patch main-9902-curl-range-validation.patch mpv-9902-curl-range-validation.patch
copy_patch main-9903-curl-compression-bounds.patch mpv-9903-curl-compression-bounds.patch
copy_patch main-9904-demux-interrupt-discarded-read.patch mpv-9904-demux-interrupt-discarded-read.patch
copy_patch main-9905-vo-frame-refs.patch mpv-9905-vo-frame-refs.patch
copy_patch main-9905-hwdec-surface-pool.patch mpv-9906-hwdec-surface-pool.patch
copy_patch main-9906-spdif-reset.patch mpv-9907-spdif-reset.patch
copy_patch ffmpeg-8800-truehd-mat-padding.patch ffmpeg-8800-truehd-mat-padding.patch

subtitle_cache_enabled=0
if [[ "${SUBTITLE_CACHE_CANDIDATE}" == "1" ||
      "${SUBTITLE_CACHE_CANDIDATE,,}" == "true" ]]; then
  # The shared main-core hunks come from Yaozhi. Its disc hunk targets a
  # private Blu-ray branch, so the baseline-compatible disc adapter lives in
  # this repository and is applied as a separate patch.
  copy_subtitle_patch 0009-demux-cache-inactive-embedded-subtitles.patch \
    mpv-9910-subtitle-cache.patch
  copy_subtitle_patch 0012-demux-enable-inactive-subtitle-cache.patch \
    mpv-9911-subtitle-cache-enable.patch
  copy_subtitle_patch 0015-demux-scope-disc-subtitle-cache-main.diff \
    mpv-9912-subtitle-cache-core.diff
  copy_local_patch mpv-main-subtitle-cache-disc.patch \
    mpv-9913-subtitle-cache-disc.patch
  subtitle_cache_enabled=1
fi

graphics_spatial_enabled=0
if [[ "${GRAPHICS_SPATIAL_CANDIDATE}" == "1" ||
      "${GRAPHICS_SPATIAL_CANDIDATE,,}" == "true" ]]; then
  copy_subtitle_patch 0001-vo_gpu_next-add-image-subtitle-colorspace-control.patch \
    mpv-9920-image-subs-colorspace.patch
  copy_subtitle_patch 0002-ao-wasapi-preserve-height-channel-layouts.patch \
    mpv-9921-wasapi-height-layouts.patch
  copy_subtitle_patch 0004-video-expose-hdr-vivid-metadata.patch \
    mpv-9922-hdr-vivid-metadata.patch
  copy_subtitle_patch 0005-ao-sdl-preserve-spatial-channel-layouts.patch \
    mpv-9923-sdl-spatial-layouts.patch
  copy_subtitle_patch 0007-swresample-use-native-canonical-input-layout.patch \
    ffmpeg-8810-native-channel-layout.patch
  copy_subtitle_patch 0003-sdl2-wasapi-spatial-speaker-mask.patch \
    sdl2-9000-spatial-speaker-mask.patch
  copy_subtitle_patch 0006-sdl2-allow-spatial-channel-counts.patch \
    sdl2-9001-spatial-channel-counts.patch
  graphics_spatial_enabled=1
fi

python3 - "${winbuild_cmake}" "${MPV_COMMIT}" "${FFMPEG_COMMIT}" \
  "${SDL2_COMMIT}" "${subtitle_cache_enabled}" "${graphics_spatial_enabled}" <<'PY'
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
mpv_commit = sys.argv[2]
ffmpeg_commit = sys.argv[3]
sdl2_commit = sys.argv[4]
subtitle_cache_enabled = sys.argv[5] == "1"
graphics_spatial_enabled = sys.argv[6] == "1"


def replace_once(text: str, old: str, new: str, label: str) -> str:
    if text.count(old) != 1:
        raise SystemExit(f"expected one {label}, found {text.count(old)}")
    return text.replace(old, new, 1)


def replace_line(text: str, pattern: str, replacement: str, label: str) -> str:
    matches = re.findall(pattern, text, flags=re.MULTILINE)
    if len(matches) != 1:
        raise SystemExit(f"expected one {label}, found {len(matches)}")
    return re.sub(pattern, replacement, text, count=1, flags=re.MULTILINE)


def remove_generated_line(text: str, pattern: str) -> str:
    return re.sub(pattern, "", text, flags=re.MULTILINE)


def remove_generated_block(text: str, pattern: str, label: str) -> str:
    matches = re.findall(pattern, text, flags=re.MULTILINE | re.DOTALL)
    if len(matches) > 1:
        raise SystemExit(f"expected at most one {label}, found {len(matches)}")
    return re.sub(pattern, "", text, count=1, flags=re.MULTILINE | re.DOTALL)


mpv_path = root / "packages" / "mpv.cmake"
mpv = mpv_path.read_text()
mpv = remove_generated_line(mpv, r"^    GIT_TAG .*$\n")
mpv = replace_once(
    mpv,
    "    GIT_REPOSITORY https://github.com/mpv-player/mpv.git\n",
    "    GIT_REPOSITORY https://github.com/mpv-player/mpv.git\n"
    f"    GIT_TAG {mpv_commit}\n",
    "mpv GIT_REPOSITORY",
)
mpv = replace_line(
    mpv,
    r"^    GIT_CLONE_FLAGS .*$\n",
    '    GIT_CLONE_FLAGS ""\n',
    "mpv clone flags",
)
mpv_patch_files = [
    "mpv-9900-secondary-sub-scale.patch",
    "mpv-9901-curl-request-start-race.patch",
    "mpv-9902-curl-range-validation.patch",
    "mpv-9903-curl-compression-bounds.patch",
    "mpv-9904-demux-interrupt-discarded-read.patch",
    "mpv-9905-vo-frame-refs.patch",
    "mpv-9906-hwdec-surface-pool.patch",
    "mpv-9907-spdif-reset.patch",
]
if subtitle_cache_enabled:
    mpv_patch_files.extend([
        "mpv-9910-subtitle-cache.patch",
        "mpv-9911-subtitle-cache-enable.patch",
    ])
if graphics_spatial_enabled:
    mpv_patch_files.extend([
        "mpv-9920-image-subs-colorspace.patch",
        "mpv-9921-wasapi-height-layouts.patch",
        "mpv-9922-hdr-vivid-metadata.patch",
        "mpv-9923-sdl-spatial-layouts.patch",
    ])
mpv_patch_command = (
    "    PATCH_COMMAND ${EXEC} git am --3way "
    + " ".join(
        f"${{CMAKE_CURRENT_SOURCE_DIR}}/{patch_name}"
        for patch_name in mpv_patch_files
    )
    + "\n"
)
mpv = remove_generated_line(
    mpv,
    r"^    PATCH_COMMAND \$\{EXEC\} git am --3way .*$\n",
)
ffmpeg_patch_files = []
if graphics_spatial_enabled:
    ffmpeg_patch_files.append(
        "${CMAKE_CURRENT_SOURCE_DIR}/ffmpeg-8810-native-channel-layout.patch"
    )
mpv = replace_once(
    mpv,
    '    UPDATE_COMMAND ""\n',
    mpv_patch_command +
    '    UPDATE_COMMAND ""\n',
    "mpv patch command anchor",
)
if subtitle_cache_enabled:
    mpv_subtitle_step = (
        "ExternalProject_Add_Step(mpv apply-subtitle-cache\n"
        "    DEPENDEES patch\n"
        "    DEPENDERS configure\n"
        "    COMMAND ${EXEC} git apply --check --ignore-whitespace "
        "--include=demux/demux.c "
        "--include=demux/demux.h "
        "--include=demux/demux_lavf.c "
        "${CMAKE_CURRENT_SOURCE_DIR}/mpv-9912-subtitle-cache-core.diff\n"
        "    COMMAND ${EXEC} git apply --ignore-whitespace "
        "--include=demux/demux.c "
        "--include=demux/demux.h "
        "--include=demux/demux_lavf.c "
        "${CMAKE_CURRENT_SOURCE_DIR}/mpv-9912-subtitle-cache-core.diff\n"
        "    COMMAND ${EXEC} git apply --check --ignore-whitespace "
        "${CMAKE_CURRENT_SOURCE_DIR}/mpv-9913-subtitle-cache-disc.patch\n"
        "    COMMAND ${EXEC} git apply --ignore-whitespace "
        "${CMAKE_CURRENT_SOURCE_DIR}/mpv-9913-subtitle-cache-disc.patch\n"
        "    WORKING_DIRECTORY <SOURCE_DIR>\n"
        ")\n\n"
    )
    mpv = replace_once(
        mpv,
        "ExternalProject_Add_Step(mpv strip-binary\n",
        mpv_subtitle_step + "ExternalProject_Add_Step(mpv strip-binary\n",
        "mpv subtitle-cache step anchor",
    )
else:
    mpv = remove_generated_block(
        mpv,
        r"ExternalProject_Add_Step\(mpv apply-subtitle-cache\n.*?\n\)\n\n",
        "mpv subtitle-cache step",
    )
mpv = re.sub(r"^        curl\n", "", mpv, flags=re.MULTILINE)
mpv = replace_once(
    mpv,
    "        angle-headers\n",
    "        angle-headers\n        curl\n",
    "mpv curl dependency",
)
if re.search(r"^        -Dlibcurl=.*$\n", mpv, flags=re.MULTILINE):
    mpv = replace_line(
        mpv,
        r"^        -Dlibcurl=.*$\n",
        "        -Dlibcurl=enabled\n",
        "mpv libcurl option",
    )
else:
    mpv = replace_once(
        mpv,
        "        -Dlibmpv=true\n",
        "        -Dlibmpv=true\n        -Dlibcurl=enabled\n",
        "mpv libcurl option anchor",
    )
mpv = replace_line(
    mpv,
    r"^        -Dpdf-build=.*$\n",
    "        -Dpdf-build=disabled\n",
    "mpv PDF option",
)
mpv_path.write_text(mpv)

ffmpeg_path = root / "packages" / "ffmpeg.cmake"
ffmpeg = ffmpeg_path.read_text()
ffmpeg = remove_generated_line(ffmpeg, r"^    GIT_TAG .*$\n")
ffmpeg = replace_line(
    ffmpeg,
    r"^    GIT_REPOSITORY https://github.com/(?:FFmpeg/FFmpeg|llawsxx/FFmpeg)\.git$\n",
    "    GIT_REPOSITORY https://github.com/llawsxx/FFmpeg.git\n"
    f"    GIT_TAG {ffmpeg_commit}\n",
    "FFmpeg repository",
)
ffmpeg = remove_generated_line(
    ffmpeg,
    r"^    PATCH_COMMAND \$\{EXEC\} git am --3way "
    r"\$\{CMAKE_CURRENT_SOURCE_DIR\}/ffmpeg-8800-truehd-mat-padding\.patch.*$\n",
)
ffmpeg = replace_once(
    ffmpeg,
    '    UPDATE_COMMAND ""\n',
    '    PATCH_COMMAND ${EXEC} git am --3way '
    '${CMAKE_CURRENT_SOURCE_DIR}/ffmpeg-8800-truehd-mat-padding.patch'
    + (" " + " ".join(ffmpeg_patch_files) if ffmpeg_patch_files else "")
    + '\n'
    '    UPDATE_COMMAND ""\n',
    "FFmpeg patch command anchor",
)
ffmpeg_path.write_text(ffmpeg)

libsdl2_path = root / "packages" / "libsdl2.cmake"
libsdl2 = libsdl2_path.read_text()
libsdl2 = replace_line(
    libsdl2,
    r"^    GIT_TAG .*$\n",
    f"    GIT_TAG {sdl2_commit}\n",
    "SDL2 GIT_TAG",
)
libsdl2 = remove_generated_line(
    libsdl2,
    r"^    PATCH_COMMAND \$\{EXEC\} git apply --3way .*$\n",
)
if graphics_spatial_enabled:
    libsdl2 = replace_once(
        libsdl2,
        '    UPDATE_COMMAND ""\n',
        '    PATCH_COMMAND ${EXEC} git apply --3way '
        '${CMAKE_CURRENT_SOURCE_DIR}/sdl2-9000-spatial-speaker-mask.patch '
        '${CMAKE_CURRENT_SOURCE_DIR}/sdl2-9001-spatial-channel-counts.patch\n'
        '    UPDATE_COMMAND ""\n',
        "SDL2 patch command anchor",
    )
libsdl2_path.write_text(libsdl2)

cmake_lists_path = root / "packages" / "CMakeLists.txt"
cmake_lists = cmake_lists_path.read_text()
start = cmake_lists.index('list(APPEND removed')
end = cmake_lists.index('list(REMOVE_ITEM repo', start)
removed_block = cmake_lists[start:end]
for token in ('"curl"', '"mbedtls"'):
    occurrences = removed_block.count(token)
    if occurrences > 1:
        raise SystemExit(f"{token} appears more than once in the removed package list")
    removed_block = removed_block.replace(token, '', 1)
cmake_lists = cmake_lists[:start] + removed_block + cmake_lists[end:]
cmake_lists_path.write_text(cmake_lists)
PY

cd "${winbuild_cmake}"

# The mpv and FFmpeg ExternalProjects are patched in place. Never reuse a
# cached tree after git-am has advanced it beyond the pinned source commit.
rm -rf \
  "${winbuild_cmake}/src_packages/mpv" \
  "${winbuild_cmake}/src_packages/ffmpeg" \
  "${winbuild_cmake}/src_packages/libsdl2" \
  "${winbuild_cmake}/build64/packages/mpv-prefix" \
  "${winbuild_cmake}/build64/packages/ffmpeg-prefix" \
  "${winbuild_cmake}/build64/packages/libsdl2-prefix"

cmake -Wno-dev --fresh \
  -DTARGET_ARCH=x86_64-w64-mingw32 \
  -DCOMPILER_TOOLCHAIN=gcc \
  -DENABLE_CCACHE=ON \
  -DSINGLE_SOURCE_LOCATION="${PWD}/src_packages" \
  -DRUSTUP_LOCATION="${PWD}/install_rustup" \
  -G Ninja \
  -S . \
  -B build64

timeout --foreground --kill-after=2m 30m ninja -j2 -C build64 download
test "$(git -C src_packages/mpv rev-parse HEAD)" = "${MPV_COMMIT}"
test "$(git -C src_packages/ffmpeg rev-parse HEAD)" = "${FFMPEG_COMMIT}"
test "$(git -C src_packages/libsdl2 rev-parse HEAD)" = "${SDL2_COMMIT}"

if [[ ! -f build64/install/bin/cross-gcc ]]; then
  timeout --foreground --kill-after=2m 30m ninja -C build64 gcc
fi

# Do not let a restored cache make an old candidate look like a fresh build.
rm -rf build64/mpv-dev-* build64/mpv-package-* build64/mpv-x86_64-*
timeout --foreground --kill-after=2m 180m ninja -C build64 mpv

dev_dir="$(find build64 -maxdepth 1 -type d -name 'mpv-dev-*' -print -quit)"
test -n "${dev_dir}"
test -f "${dev_dir}/libmpv-2.dll"
test -f "${dev_dir}/libmpv.dll.a"
test -d "${dev_dir}/include/mpv"

cp "${dev_dir}/libmpv-2.dll" "${OUTPUT_DIR}/libmpv-2.dll"
cp "${dev_dir}/libmpv.dll.a" "${OUTPUT_DIR}/libmpv.dll.a"
cp -a "${dev_dir}/include" "${OUTPUT_DIR}/include"

verify_script="${script_dir}/../third_party/media_kit_libs_windows_video/windows/verify_libmpv.cmake"
test -f "${verify_script}"
cmake \
  "-DMPV_DLL=${OUTPUT_DIR}/libmpv-2.dll" \
  "-DMPV_IMPORT_LIBRARY=${OUTPUT_DIR}/libmpv.dll.a" \
  -P "${verify_script}"

nm -g "${OUTPUT_DIR}/libmpv.dll.a" > "${OUTPUT_DIR}/libmpv.dll.a.symbols"
for symbol in \
  mpv_create \
  mpv_initialize \
  mpv_command \
  mpv_set_wakeup_callback \
  mpv_render_context_create \
  mpv_render_context_set_update_callback \
  mpv_render_context_render \
  mpv_render_context_free; do
  grep -Fq "${symbol}" "${OUTPUT_DIR}/libmpv.dll.a.symbols"
done

strings -a "${OUTPUT_DIR}/libmpv-2.dll" > "${OUTPUT_DIR}/libmpv-2.strings"
for marker in \
  secondary-sub-scale \
  hwdec-extra-frames \
  audio-spdif \
  'Server ignored range request at offset' \
  'read interrupted:'; do
  grep -Fq "${marker}" "${OUTPUT_DIR}/libmpv-2.strings"
done
if [[ "${subtitle_cache_enabled}" == "1" ]]; then
  grep -Fq 'using cached packets for stream' "${OUTPUT_DIR}/libmpv-2.strings"
fi
if [[ "${graphics_spatial_enabled}" == "1" ]]; then
  for marker in image-subs-colorspace hdr-vivid; do
    grep -Fq "${marker}" "${OUTPUT_DIR}/libmpv-2.strings"
  done
fi

cat > "${OUTPUT_DIR}/BUILD_MANIFEST.txt" <<EOF
CovePlayer libmpv candidate
Yaozhi source: $(git -C "${YAOZHI_SOURCE_DIR}" rev-parse HEAD)
mpv source: ${MPV_COMMIT}
FFmpeg source: ${FFMPEG_COMMIT}
SDL2 source: ${SDL2_COMMIT}
winbuild source: $(git -C "${WINBUILD_DIR}" rev-parse HEAD)
winbuild-cmake source: $(git -C "${winbuild_cmake}" rev-parse HEAD)
patches: secondary-sub-scale, curl-range, compression-bounds, interrupted-read,
         vo-frame-refs, hwdec-surface-pool, spdif-reset, truehd-mat-padding
$(if [[ "${subtitle_cache_enabled}" == "1" ]]; then echo '         subtitle-cache'; fi)
$(if [[ "${graphics_spatial_enabled}" == "1" ]]; then echo '         graphics-spatial (image subtitle colorspace, HDR Vivid metadata, WASAPI/SDL spatial layouts)'; fi)
deployment: manual review required; current CovePlayer DLL is not replaced
EOF
