# CovePlayer Third-Party Notices

Inventory date: 2026-09-07

This document records the direct Flutter dependencies, Android components, and
bundled third-party assets used by CovePlayer `0.1.1+20260905`. It is shipped
both as an application asset and beside every release bundle.

This inventory complements, and never replaces, Flutter-generated `NOTICES.Z`.
`NOTICES.Z` contains license material for Flutter packages and transitive
dependencies selected for a particular target. Release packaging must retain it
inside the generated application assets, together with this file and the
component notices named below.

## Flutter and Dart

| Component | Version | License | Source |
| --- | --- | --- | --- |
| Flutter SDK and Dart SDK | Flutter 3.47.2 / Dart 3.13.2 | BSD-3-Clause | https://github.com/flutter/flutter |
| cached_network_image | 3.4.1 | MIT | https://github.com/Baseflow/flutter_cached_network_image |
| canvas_danmaku | 0.2.6 (CovePlayer local build) | MIT | https://github.com/bggRGjQaUbCoE/canvas_danmaku |
| charset | 2.0.1 | Apache-2.0 | https://pub.dev/packages/charset |
| connectivity_plus | 7.3.1 | BSD-3-Clause | https://github.com/fluttercommunity/plus_plugins |
| crypto | 3.0.7 | BSD-3-Clause | https://github.com/dart-lang/core |
| cryptography | 2.9.0 | Apache-2.0 | https://github.com/dint-dev/cryptography |
| cupertino_icons | 1.0.9 | MIT | https://github.com/flutter/packages |
| device_info_plus | 13.2.0 | BSD-3-Clause | https://github.com/fluttercommunity/plus_plugins |
| dynamic_color | 1.9.0 | Apache-2.0 | https://github.com/material-foundation/flutter-packages |
| ffi | 2.2.0 | BSD-3-Clause | https://github.com/dart-lang/native |
| fvp | 0.33.1 (CovePlayer local build) | BSD-3-Clause; MDK native terms below | https://github.com/wang-bin/fvp |
| file | 7.0.1 | BSD-3-Clause | https://github.com/google/file.dart |
| file_selector | 1.1.0 | BSD-3-Clause | https://github.com/flutter/packages |
| fluent_ui | 4.16.1 | BSD-3-Clause | https://github.com/bdlukaa/fluent_ui |
| flutter_cache_manager | 3.4.2 | MIT | https://github.com/Baseflow/flutter_cache_manager |
| flutter_secure_storage | 11.0.0 | BSD-3-Clause | https://github.com/juliansteenbakker/flutter_secure_storage |
| http | 1.6.0 | BSD-3-Clause | https://github.com/dart-lang/http |
| liquid_glass_widgets | 1.16.1 | MIT | https://pub.dev/packages/liquid_glass_widgets |
| material_color_utilities | 0.13.0 | Apache-2.0 | https://pub.dev/packages/material_color_utilities |
| media_kit | 1.2.6 | MIT | https://github.com/media-kit/media-kit |
| media_kit_video | 2.0.1 | MIT | https://github.com/media-kit/media-kit |
| media_kit_libs_video | 1.0.7 | MIT package license; see native notice below | https://github.com/media-kit/media-kit |
| media_kit_libs_windows_video | 1.0.11 (CovePlayer local build) | MIT package license; native libmpv notices below | https://github.com/media-kit/media-kit |
| NipaPlay-Reload release-name parser | adapted source | MIT | https://github.com/MCDFsteve/NipaPlay-Reload |
| package_info_plus | 10.2.1 | BSD-3-Clause | https://github.com/fluttercommunity/plus_plugins |
| path_provider | 2.1.6 | BSD-3-Clause | https://github.com/flutter/packages |
| sentry_flutter | 9.29.0 | MIT | https://github.com/getsentry/sentry-dart |
| smb_connect | 0.0.9 | Apache-2.0 | https://pub.dev/packages/smb_connect |
| socks5_proxy | 2.1.1 | MIT | https://github.com/LacticWhale/socks_dart |
| url_launcher | 6.3.2 | BSD-3-Clause | https://github.com/flutter/packages |
| win32 | 6.3.0 | BSD-3-Clause | https://github.com/halildurmus/win32 |
| xml | 7.0.1 | MIT | https://github.com/rrousselGit/xml |

## Android components

| Component | Version | License or terms | Source |
| --- | --- | --- | --- |
| AndroidX Media3 (ExoPlayer, UI, Session, Database, DataSource) | 1.11.1 | Apache-2.0 | https://github.com/androidx/media |
| Media3 FFmpeg decoder | 1.11.1+1 | Android wrapper Apache-2.0; bundled FFmpeg LGPL-2.1-or-later | https://github.com/putdotio/media3-ffmpeg-decoder |
| libass-android (ass-media and ass-kt) | 0.6.0-beta01 | MIT; native dependencies have separate licenses | https://github.com/peerless2012/libass-android |
| Google Cast Framework SDK | 22.3.1 | Google Play services SDK terms | https://developers.google.com/cast/docs/android_sender |

Google Cast Framework is distributed under the Google Play services SDK terms,
not an open-source license. Its applicable notices and terms must remain with
Android release materials as required by Google.

The Media3 FFmpeg decoder AAR is used for the optional audio renderer. The
current integration includes the AAR's `META-INF/media3-ffmpeg-decoder/`
notice files and enables the prebuilt ARM and x86 audio decoder binaries for
the codecs documented by that artifact, including Opus, FLAC, AAC, AC-3,
E-AC-3, DTS, TrueHD, Vorbis, ALAC and PCM variants. The AAR also contains an
experimental video renderer, but Cove does not enable that renderer. Before a
public release, retain the matching FFmpeg source archive and the upstream
replacement/relinking instructions required for the distributed native
binary.

The libass-android native binary includes libass and links Expat, Fontconfig,
FriBidi, FreeType, HarfBuzz and libunibreak. These components have their own
licenses. The existing libass ISC notice is in `assets/licenses/libass-ISC.txt`;
review and retain the notices and any distribution obligations for the exact
native dependency versions before a public release.

libass-android MIT license:

```text
Copyright (c) 2025 peerless2012

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## MDK native components

CovePlayer uses the vendored fvp 0.33.1 Dart/Flutter wrapper, with local fixes
for Flutter version metadata, awaitable disposal, serialized texture lifecycle,
snapshot request identities and SDK extraction through Flutter plugin links.
The wrapper retains its upstream LICENSE in
third_party/fvp/LICENSE. Android and Windows builds pin the native MDK SDK to
the upstream v0.32.0 release rather than fetching an unversioned nightly.
SDK archives and extracted build dependencies are not committed.

The native MDK SDK has separate permission terms from the BSD-licensed wrapper.
Its upstream README and header notices, and the FFmpeg/libass notices included
in the selected SDK, must be retained when distributing those native binaries.
The SDK must not be relabeled as BSD or MIT. This integration does not copy
NipaPlay application source code. The original MDK copyright and permission
notice, fvp BSD text, FFmpeg LGPL-2.1 text and libass ISC text are bundled in
assets/licenses/. These notices do not replace the corresponding-source and
relinking obligations of native FFmpeg distributions; review the exact native
binary distribution before a public release.

## MediaKit native components

`media_kit`, `media_kit_video`, and `media_kit_libs_video` are MIT-licensed
Flutter packages. The target-specific native player and codec binaries selected
by `media_kit_libs_video`, including libmpv where present, have their own
component-level copyright and license obligations. Those obligations depend on
the exact platform binary set, so this project does not relabel the Flutter
packages as libmpv licenses. Preserve the generated `NOTICES.Z` and any native
binary notices from the selected MediaKit distribution in every release.

Windows additionally uses the local `media_kit_libs_windows_video` build
override. Its pinned `mpv-dev` archive is produced by the
`zhongfly/mpv-winbuild` project and contains the upstream mpv/libmpv binary;
retain the archive's LGPL/GPL and dependent-library notices with the generated
native notices when packaging Windows releases.

## Bundled assets

| Asset or component | License or terms | Attribution and retained material |
| --- | --- | --- |
| Anime4K GLSL shaders | MIT | Anime4K by bloc97. The exact shader origins and SHA-256 values are in `assets/shaders/NOTICE.md`; the full MIT text is in `assets/shaders/LICENSE`. |
| HarmonyOS Sans SC | HarmonyOS Sans Fonts License Agreement | Copyright 2021 Huawei Device Co., Ltd. The unmodified font license text is bundled as `assets/fonts/HarmonyOS_Sans_SC_LICENSE.txt`. |

## Distribution requirements

- Keep this file and the generated `NOTICES.Z` in Android, Windows, and Web
  release outputs.
- Keep the Anime4K and HarmonyOS Sans license files in their packaged Flutter
  assets.
- Do not remove copyright, license, or attribution headers from bundled
  shaders, fonts, generated notices, or native binary notice material.
- When upgrading a direct dependency or a native binary distribution, refresh
  this inventory and review its generated notices before publishing.
