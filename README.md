<div align="center">
  <h1>CovePlayer</h1>
  <p><strong>面向 Emby 与 Jellyfin 的跨平台媒体客户端</strong></p>
  <p>连接自己的媒体服务器，在 Android 和 Windows 上浏览与播放媒体。</p>
  <p>
    <a href="https://github.com/qianqi32/CovePlayer/releases"><img alt="Release" src="https://img.shields.io/github/v/release/qianqi32/CovePlayer?style=flat-square&amp;label=release"></a>
    <a href="https://github.com/qianqi32/CovePlayer/actions/workflows/ci.yml"><img alt="Verify" src="https://img.shields.io/github/actions/workflow/status/qianqi32/CovePlayer/ci.yml?style=flat-square&amp;label=verify"></a>
    <img alt="Android API 26+" src="https://img.shields.io/badge/Android-API%2026%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white">
    <img alt="Flutter 3.47" src="https://img.shields.io/badge/Flutter-3.47-02569B?style=flat-square&amp;logo=flutter&amp;logoColor=white">
  </p>
</div>

> [!NOTE]
> CovePlayer 不提供、托管、索引或分发媒体内容。请只连接自己拥有或获授权访问的服务。

## 项目简介

CovePlayer 是以用户自有 Emby/Jellyfin 服务为中心的 Flutter 客户端，重点是多服务器管理、稳定的播放协商、统一的本地与远程媒体入口，以及可调整的字幕、弹幕和播放器体验。

## 核心能力

| 范围 | 当前能力 |
| --- | --- |
| 服务器 | Emby/Jellyfin 登录、多服务器与线路管理、TV 手机扫码批量配置、局域网服务器发现、媒体库、搜索与输入补全、收藏、继续观看、季集和人物详情 |
| 媒体来源 | Emby、Jellyfin、WebDAV、SMB、本地文件与目录（含 Android SAF）；本地目录先登记为媒体库卡片，点击后进入浏览；统一进入共享播放器 |
| 播放 | `PlaybackInfo` 协商、Direct Play/Stream/Transcode、续播、章节与片头片尾、队列连播、媒体源/码率/字幕烧录切换、音轨与外挂字幕；MPV 音频播放支持按曲目或专辑应用文件 ReplayGain 标签 |
| 播放器 | Android Media3 默认内核、可选 MPV/MDK、播放中横竖屏切换、Windows MediaKit/libmpv 与可选 MDK、Windows 受管外部 mpv、Android Google Cast、Android/Windows 局域网 DLNA 投屏、画中画、键盘/系统媒体键与触屏手势、二维码配对的局域网网页遥控 |
| 字幕与弹幕 | 字幕自动发现和编码转换、播放中添加字幕、样式与时间轴检索；可手动保存简繁转换或整轨 AI 翻译，也可启用默认关闭的自动简繁转换；本地 XML、自定义/官方弹幕 API、多来源轨道、过滤、偏移和剧集匹配记忆 |
| 数据与诊断 | 追剧日历（Trakt、服务器剧集、TMDB/TVmaze 日期回退及 Bangumi 分集日期/周表）、图片与媒体快照缓存、Android 离线下载、WebDAV 完整备份和偏好同步、分阶段服务器网络诊断、Android/Windows 跨启动崩溃报告、播放设备状态和稳定 GitHub Release 更新检查 |
| 界面 | Android 手机和平板使用 Cupertino，Windows 使用 Fluent，电视保留遥控布局 |
| 组件中心 | Android 移动端内置 TMDB、豆瓣和 Bangumi，支持预览、添加至首页、导入 JS 与订阅 FWD。内置组件初始化失败时，可在组件中心单独重试。页面模板在页面管理中导入，长按自定义页面可复制配置。 |

Android 文件管理器可通过「打开方式 → CovePlayer」直接播放视频。进入「本地视频」后，系统视频库默认用封面网格展示全部视频。点左上方的视图名称可切换文件夹、目录树和全部视频，系统会记住选择。底部可直接切换浏览、继续观看、收藏和历史。文件夹可排除或恢复。长按视频可多选并连续播放，或一次加入同一个播放列表。视频库首页可点底部搜索按钮。右上角还可进入播放列表，或从更多菜单打开文件和播放 HTTP(S) 链接。系统能识别为同一文件时，文件管理器、应用内选取和本地媒体库共享续播进度。目录可读时，播放器会自动匹配同目录的外挂字幕。

第三方 Android 应用可通过视频 Intent 传入播放队列、起播位置、外挂字幕和 HTTP 请求头，也可请求返回播放结果。文件管理器入口支持 Media3 和 MPV，偏好 MDK 时使用 Media3。Android 本地视频遇到 Media3 解码失败时会在当前播放器内切换到 MPV。

Media3 遇到解码资源被回收，或在播放中检测到可由其他系统解码器接替的故障时，会在当前播放会话内有限重试，并保留播放位置、暂停状态和队列。

## 平台状态

| 平台 | 状态 | 主要边界 |
| --- | --- | --- |
| Android | 主要交付平台 | API 26+；Media3 默认，MPV/MDK 可选；离线缓存播放保持 Media3；Cast 依赖设备可用的 Google Play 服务 |
| Windows | 可构建与发布 | x64；MediaKit/libmpv、DLNA 投屏、原生 minidump 诊断和触屏播放器手势；同时提供无需安装的便携 ZIP 与无需管理员权限的安装程序 |
| Android TV | 预览版，提供 ARMv7/ARM64 包 | 同样要求 API 26+；遥控器与实际解码能力仍需目标设备验收 |
| Linux / iOS | 未承诺交付 | 当前仓库没有完整构建与验收链路 |

## 快速开始

需要 Flutter 3.47.2、Dart 3.13.2、JDK 17，以及目标平台对应的 Flutter 工具链。

```powershell
flutter pub get
flutter devices
flutter run -d <设备 ID>
```

在手机的「设置 → 第三方服务」或桌面的「同步」中配置 TMDB、Trakt、Simkl 和弹弹Play。官方构建可内置四项服务的配置，用户可自行替换 TMDB、Trakt 和 Simkl 的应用凭据。TMDB 可填写 API Key 或读取访问令牌，自定义 API 地址会收到该凭据。Trakt 需要 Client ID 和 Client Secret，Simkl 需要 Client ID，申请时请复制各账户页的回调地址。更换应用需重新登录，Trakt 待同步记录会清除。进入「弹弹Play → 添加弹幕 API」即可粘贴兼容的服务地址，无需申请弹弹Play 应用。用户填写的应用凭据和弹幕地址仅在本机保存，不随偏好导出或同步。

开发者配置、平台构建、正式签名和发布流程见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。

## 代码质量门禁

本地提交前运行：

```powershell
dart run tool/check_architecture.dart --changed
```

需要检查整个 `lib/` 时使用 `--all`。检查器会约束文件、类和方法规模，并阻止页面直接访问 HTTP、安全存储或原生 Channel。CI 会执行同一结构检查。

## 目录约定

```text
lib/
  app/       根应用、路由、主题和跨页面 UI 壳层
  core/      不依赖具体功能页的配置、网络、存储、诊断和共享契约
    domain/  跨 feature/player 复用的值对象与接口
  features/ 以业务能力组织的页面、控制器和服务
  player/   Media3/MPV/MDK 等播放器适配器与平台通道契约
docs/        版本化项目文档
tool/        构建、发布、fixture 和架构检查脚本
test/        按业务域归档的测试与 fixture
```

新增代码遵循依赖方向：`core/domain` 不依赖页面或播放器，`core` 和 `player` 不直接依赖 `features`；跨层共享类型直接放入并引用 `core/domain`。每个业务目录内部优先按页面、数据访问、交互/控制器和平台实现分组，避免继续把不同职责堆回单一文件。

## 项目文档

| 文档 | 内容 |
| --- | --- |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | 开发环境、配置、构建、验证和发布 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 当前模块职责、状态所有权和关键调用链 |
| [docs/THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md) | 直接依赖、原生组件和随包资源的许可证归属 |

## 隐私与安全边界

- Android 的偏好、服务器会话、登录密码、远程媒体及 WebDAV 凭据统一保存在应用私有且禁止系统备份的数据中，不依赖 Android Keystore；密码不进入服务器会话模型、导出文件或同步文件。
- 跨设备迁移使用应用内完整备份。
- 弹幕请求不携带媒体服务器令牌、媒体 URL、请求头或播放会话标识。
- 整轨 AI 翻译仅在确认服务商和可能费用后发送字幕文本；结果独立保存在应用数据中，不覆盖原文件。简繁转换支持可读取的 UTF-8 SRT、VTT、ASS 和 SSA，可手动保存或在设置中开启自动转换（默认关闭）；图形、烧录和无法独立读取的字幕不支持，字幕样式的实际显示取决于播放器。
- LogVar 弹幕端点支持对可验证的腾讯或芒果作品地址确认并记住本季集数偏移；仅在账户、季、作品、媒体版本及候选均符合条件时使用，条件不明时需手动选择。版本依据媒体元数据判断，不能识别所有不同剪辑。端点的认证路径或参数不写入新的弹幕磁盘缓存；旧缓存不会自动删除。
- 崩溃报告在设备内脱敏保存，匿名远程上报默认关闭并需要用户主动同意。
- WebDAV 手动备份可独立选择应用偏好、弹幕设置、服务器会话、服务器观看记录、网络代理、AI 字幕服务和 Trakt 授权与关注。后三项含认证凭据，默认不选，只能从加密备份恢复；Trakt 旧刷新令牌可能已轮换，恢复后可能需要重新登录，AI 字幕用量计数不迁移。备份使用已配置的 WebDAV 密码派生密钥并通过 AES-256-GCM 加密，不另设备份口令；未配置密码时不能上传备份。更换 WebDAV 密码后恢复旧备份需输入原密码。恢复只应用备份选中的内容。自动偏好同步仍只处理固定白名单内的偏好。本地偏好导出是另一种不加密且不含会话、代理及服务凭据的格式。
- WebDAV 默认最多保留最近 10 份历史备份，也可选择仅保留最新一份；上传成功后按所选策略清理本应用历史文件。仅支持当前格式的加密 WebDAV 备份。若远端已有明文备份，请改用新的备份目录。
- 网络路由支持按服务设置 HTTP 或 SOCKS5 代理、局域网直连及域名范围，并可对指定地址发起代理检查。SOCKS5 用于通过应用共享 HTTP 客户端发起的 Dart 请求；Android Media3、MPV 等原生播放内核的视频流不由这项设置代理。
- 实验室中的“忽略 SSL 证书错误”默认开启，只作用于自有服务器、播放和 WebDAV；关闭后新建请求和播放会话恢复平台证书校验，第三方 API 始终保持校验。
- Windows 便携包将普通数据和安全存储隔离到应用目录下的 `userdata/`；DPAPI 数据绑定当前 Windows 用户与设备。
- 构建期服务配置不会作为独立文件进入发行包，但编译进客户端的凭据仍可能被逆向提取。

## 许可证

CovePlayer 自有代码采用 [GNU Affero General Public License v3.0](LICENSE)（SPDX AGPL-3.0-only）。发布修改版时请保留版权与许可声明，并按协议提供对应源代码。若用户通过网络与修改版交互，也须向这些用户提供获取对应源代码的途径。

第三方组件仍受各自许可证约束。发行物必须随附 [docs/THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md)、MediaKit 原生 notices 及适用的版权和许可证文本；Anime4K 资源许可证见 [assets/shaders/LICENSE](assets/shaders/LICENSE)。
