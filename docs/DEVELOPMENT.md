# CovePlayer 开发指南

本文集中记录本地开发、构建、验证和发布。模块边界见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 环境与启动

- Flutter 3.47.2 / Dart 3.13.2
- JDK 17
- Android SDK（最低 API 26）
- Windows 构建需要 Visual Studio C++ 桌面工具链

```powershell
flutter pub get
flutter doctor
flutter devices
flutter run -d <设备 ID>
```

Android 使用 AGP 9.0.1 Built-in Kotlin。`sentry_flutter` 当前仍会触发独立 Kotlin Gradle Plugin 告警，升级依赖前需确认上游兼容性。

## 本地服务配置

复制配置模板：

```powershell
Copy-Item config/cove_config.json.example config/cove_config.json
```

本地文件可配置 TMDB、弹弹 Play、Simkl、Sentry 和 Trakt。在 `config/cove_config.json` 的 `trakt.clientId`、`trakt.clientSecret` 填写 Trakt 应用授权信息，再用下述脚本构建；留空时相关功能会明确提示未配置。文件已被 Git 忽略，构建脚本通过 `tool/seal_services.dart` 生成临时构建配置；不要提交、打印或写入发布说明。编译进客户端的凭据仍可被提取。本地打包脚本默认不注入弹弹 Play 和 Trakt 的客户端密钥；只有凭据所有者明确接受可提取风险时才使用下述开关。若需要保护密钥，应另行部署授权代理。

Trakt 账户授权用于已看同步；Android TV 的“Trakt 我的”使用设备码授权，手机、平板和桌面端使用浏览器授权回调。Trakt 应用需要登记精确的 `coveplayer://oauth/trakt` 回调地址，Windows 桌面端还需要系统 WebView2。账户设置中的已看同步默认关闭；开启后，服务端剧集看完且系列具有 TMDB ID 和季集号时，优先用剧集 TMDB ID 向 Trakt 发送完成 scrobble，否则用系列 TMDB ID 与季集号单向写入已看历史。失败记录留在本机，可在账户页查看并手动重试；本地视频和无法可靠匹配的剧集不会按标题猜测上报。Trakt 令牌和待同步队列不进入 WebDAV 偏好备份。

需要完整私有配置的 Android Debug 包使用：

```powershell
.\tool\build_android_debug.ps1
```

## 构建

```powershell
flutter build apk --release
flutter build windows --release
```

Windows 必须分发完整的 `build/windows/x64/runner/Release/`。

本地 Beta 统一使用：

```powershell
.\tool\package_beta_release.ps1
```

脚本默认生成 Android ARM64、Android TV ARMv7、Windows x64 便携包与安装程序。`-SkipWindowsInstaller` 可跳过 Windows 安装程序；`-UpdateLogPath <文件>` 可附带更新日志。`-AllowClientDandanSecret` 与 `-AllowClientTraktSecret` 分别显式注入本地弹弹 Play 和 Trakt 凭据，包括可提取的密钥；未启用时对应功能显示未配置。发布版本为 `<version>-<9 位 Git 哈希>+<Git 提交数>`，产物如 `CovePlayer_android_<发布版本>_arm64-v8a.apk`，输出位于 `dist/CovePlayer_<发布版本>/`。`pubspec.yaml` 中的 `+1` 是非发布构建的占位值，发布时 Android `versionCode` 使用完整 Git 历史的提交数；旧日期编号的 APK 无法被较小 `versionCode` 的新包直接覆盖升级。正式发布保持 `vX.Y.Z` 标签和独立的发布阶段。

Windows 便携包通过根目录的 `CovePlayer.portable` 标记启用 `userdata/`；安装版使用系统用户数据目录。

## Windows libmpv

项目通过 `third_party/media_kit` 保留 Windows 回调销毁修复，并通过 `third_party/media_kit_libs_windows_video` 固定本地 libmpv 包。不要用独立 `mpv.exe` 替换 `libmpv-2.dll`。

`.github/workflows/build-libmpv-candidate.yml` 可手动生成核心、字幕缓存或 graphics/spatial 候选包，但不会自动替换发行 DLL。候选晋级必须同时满足：

1. 构建清单、ABI 与能力标记检查通过；
2. Emby、Jellyfin、Emya 的 Direct Play/Stream、转码和 Range 场景有真实结果；
3. D3D11VA、字幕切换、HDR/音频适用场景、窗口重挂载和退出无回归；
4. 固定基线与回滚路径仍然保留；
5. 结果来自 CovePlayer 实际播放，不能用独立 `mpv.exe` 或字符串检查替代。

候选构建产生的 `BUILD_MANIFEST.txt` 应随验收记录保存。

## MDK 构建与能力边界

Android 与 Windows 可在共享播放器设置中选择 MDK，普通服务器播放可在播放中切换内核；离线缓存保持 Media3，来源拥有生命周期的本地播放不提供会话内切换内核。

`third_party/fvp` 是本地维护的 fvp 0.33.1，原生 SDK 固定为 v0.32.0。首次构建从上游获取对应平台 SDK，后续复用插件真实目录下的本地缓存；SDK 归档和解压目录不纳入源码提交。Windows 发布仍须分发完整目录，包括 `fvp_plugin.dll`、`mdk.dll` 及其编解码依赖。

MDK 复用现有控制层、请求头、续播、字幕、音轨和会话上报，支持截图及原生逐帧跳转。当前纹理输出使用 SDK 默认的 SDR 色彩空间，HDR 内容由 SDK 映射到 SDR，不宣称 HDR 显示直通；双字幕和字幕延迟未开放。原生组件许可文本随 Flutter assets 打包，公开分发前仍需核对原生二进制的对应源码与许可义务。

## Android 签名

本地正式签名需要同时提供：

```text
COVE_KEYSTORE_PATH
COVE_KEYSTORE_PASSWORD
COVE_KEY_ALIAS
COVE_KEY_PASSWORD
```

缺少任一项时，打包脚本生成带 `-test-release` 后缀的测试证书 APK。测试证书与正式证书不能互相覆盖安装。

GitHub Actions 使用 `COVE_KEYSTORE_BASE64` 和其余三个同名 Secrets。签名材料不得进入仓库、日志或发行说明。

## 验证与发布门禁

CI 执行架构检查、格式检查、静态分析和测试。只修改文档时，检查 Markdown 链接和 `git diff --check` 即可；修改平台桥、原生 Runner 或发布脚本时，额外构建受影响平台。

发布前至少记录应用版本、Git 版本点、平台/设备、服务版本、媒体格式、操作步骤、实际结果和脱敏日志。构建成功不能替代真实设备、真实服务与真实媒体验收。

稳定发布应覆盖声明支持的平台和关键路径：

- Android：覆盖升级、前后台、方向/PiP、Media3/MPV、字幕弹幕与离线下载；
- Android TV/Cast：遥控器焦点、解码能力、发现、断连与转码回退；
- Windows：DPI/多显示器、窗口恢复、媒体键、字幕、libmpv 生命周期；
- 服务与来源：Emby/Jellyfin、根路径与 `/emby`、SMB/WebDAV Range 和取消。

未完成实际验收的平台不得在发布说明中宣称已支持。

## CI 与 GitHub Release

| 工作流 | 触发 | 作用 |
| --- | --- | --- |
| `.github/workflows/ci.yml` | `main` 推送、Pull Request | 常规质量检查 |
| `.github/workflows/release.yml` | 手动或 `v*` 标签 | 手动构建测试包或签名验收包，版本标签构建 Android 和 Windows 并按签名状态发布 |
| `.github/workflows/build-libmpv-candidate.yml` | 手动 | 生成 libmpv 候选包 |

Release 工作流从 Actions Secrets 读取 `COVE_TMDB_READ_ACCESS_TOKEN`、`COVE_TRAKT_CLIENT_ID`、`COVE_TRAKT_CLIENT_SECRET`、`COVE_SIMKL_CLIENT_ID`、`COVE_DANDAN_PLAY_APP_ID` 和 `COVE_DANDAN_PLAY_APP_SECRET`。Trakt 和弹弹 Play 各自的两项必须成对填写。未配置的服务不内置凭据。Simkl 回调地址为 `coveplayer://oauth/simkl`。Android 和 Windows 构建使用 AES-GCM 打包配置，解密材料也会随客户端分发，只能避免直接明文存放。仅配置服务商允许分发的应用信息。

全量测试在 Verify 工作流中执行。Release 工作流单独执行静态分析和构建，手动运行默认使用测试签名，不创建 Release。在 main 上勾选 signed_android 时只构建正式签名 Android 验收包，从 android-apks 下载；签名配置不完整时构建失败。正式签名通过 Settings → Secrets and variables → Actions 配置上文四项 Secrets。编译进客户端的配置可被提取，不适合存放私密服务凭据。

发布工作流以标签提交的完整 Git 历史提交数作为构建号。首次发布后应沿用同一主线，避免重写历史导致构建号回退。

标签必须与 `pubspec.yaml` 的语义版本一致，例如 `version: 0.1.0+1` 对应 `v0.1.0`。正式签名不完整时只保留测试 Artifact，不创建 GitHub Release；`alpha`/`beta` 创建预发布，`stable` 创建正式 Release。

首个正式版从 `0.1.0` 开始，不迁移测试版数据。Android 同包名换签名需要卸载测试版再安装，卸载会删除应用本地数据。后续发布沿用正式签名，并确保构建号递增。

应用内更新检查只接受非草稿、非预发布且标签符合 `vX.Y.Z` 的稳定 Release，并只打开发布页，不自动安装。
