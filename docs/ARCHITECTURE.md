# CovePlayer 架构

本文只描述稳定的模块边界、状态所有权和关键调用链。产品与构建入口见 [README.md](../README.md) 和 [DEVELOPMENT.md](DEVELOPMENT.md)。

## 系统概览

```text
lib/main.dart
  -> 平台存储、诊断与 MediaKit 初始化
  -> CovePlayerApp
       -> AppPreferences
       -> SessionController
       -> AppRoutes
            -> Emby/Jellyfin 页面 -> MediaServerRepository
            -> 本地/SAF/SMB/WebDAV -> MediaSource
            -> PlayerPage -> Media3 / MPV / MDK / Web
```

Flutter 负责共享界面、服务器协议、播放协商和业务状态。Android Kotlin 负责 Media3、MediaSession、下载、Cast 与系统能力；Windows Runner 负责窗口、单实例、文件打开和原生消息；Web 播放受浏览器格式与 CORS 限制。

## Android 表现层

`AppPreferences.visualStyle` 按设备决定界面风格，手机和平板统一使用 Cupertino，旧主题偏好不再读取或写入。Windows 保留 Fluent，电视保留遥控布局。

Cupertino 表现层只组合共享业务状态和动作：服务器列表仍由 `SessionController` 持有，私有媒体请求仍由 `MediaServerRepository` 执行，路由仍使用 `AppRoutes`，设置仍写入同一个 `AppPreferences`。`CupertinoLibraryController` 只负责当前来源及首页/媒体库区块的展示快照和取消边界；无服务器公开发现使用独立 `TmdbDiscoveryItem`，不得转换为服务器 `MediaItem` 或进入播放、收藏、历史、下载和同步链路。

当前 Cupertino 根壳层包含媒体、观看、资源、设置四个根页面及独立搜索入口。媒体首页、公开首页、私有/公开搜索、媒体库、私有详情、观看、资源、设置一级页、服务器连接表单和服务器图标页已有独立 Cupertino 表现层；部分子页面继续复用共享业务页面。Android TV 保留原有十英尺布局，Windows 继续使用 Fluent；候选实现、下一步与尚未验收的范围见 iOS 风格 V1 计划。

## 模块边界

| 目录 | 职责 |
| --- | --- |
| `lib/app/` | 根应用、路由、本地化、主题和共享 UI |
| `lib/core/domain/` | 跨模块值对象与接口，不依赖页面或具体播放器 |
| `lib/core/` | 配置、网络、缓存、存储、诊断和更新检查 |
| `lib/features/servers/` | 登录、会话、线路和服务器管理 |
| `lib/features/library/` | 浏览、搜索、详情和本地/远程媒体来源 |
| `lib/features/player/` | 播放协商、播放页、上报、离线、字幕和弹幕 |
| `lib/player/` | Media3/MPV/MDK 适配器与平台通道契约 |
| `android/app/src/main/kotlin/com/coveplayer/app/` | Android 原生播放、下载和 Cast |
| `windows/runner/` | Windows 窗口与 Runner 集成 |
| `tool/` | 构建、发布和架构检查脚本 |

Android TV 的服务器添加入口可启动一次性局域网配置服务：电视展示短时二维码，手机网页既可手动填写配置，也可通过 Android 深链唤起手机端 CovePlayer，选择并转移已有登录会话。TV 会逐台验证收到的登录令牌，最终持久化仍由 `SessionController` 执行。二维码不包含服务器凭据，配置令牌五分钟过期且仅允许提交一次；局域网发现只提供地址候选，不写入会话。

Android 与 Windows 共用 Dart 层 SSDP/UPnP AVTransport 实现；Android 仅在发现期间通过平台通道持有组播锁。DLNA 接收端不接收 Cove 的认证请求头，控制与进度只按设备 SOAP 响应更新；Android 未发现 DLNA 时仍可进入 Google Cast 路径。

`core`、`player` 和各 feature 可以依赖 `core/domain`，但 `core` 与 `player` 不反向依赖 feature。跨层类型放入 `core/domain`；页面可以组合服务，但不直接实现 HTTP、存储或原生 Channel。应用入口通过构造参数组装依赖，项目不使用全局服务定位器。

## 状态所有权

- `AppPreferences`：界面、播放器、字幕、弹幕、网络和显示偏好。
- `SessionController`：服务器列表、当前会话、线路和服务健康状态。
- `MediaServerRepository`：媒体浏览、详情、图片、`PlaybackInfo`、章节和播放上报。
- `MediaSource`：本地、SAF、SMB 和媒体 WebDAV 的浏览、播放解析和资源生命周期。
- `PlayerPage`：当前播放会话、控制层、字幕/弹幕和播放器切换。

长生命周期状态由根应用持有；页面状态留在对应 feature。网络请求、播放计划和来源代理都必须支持取消，并在页面退出或播放器替换时释放资源。

## 服务器与媒体来源

```text
登录 -> SessionController -> ServerAuthenticator -> SessionStore
浏览 -> MediaServerRepository -> 可中止 HTTP -> Emby/Jellyfin API
播放 -> PlaybackInfo -> PlaybackResolver -> PlaybackTarget -> PlayerSource
```

Emby 兼容服务可能使用 `/emby` 根路径，只在已定义的兼容失败条件下探测。新增请求应复用仓库的鉴权、取消、超时和错误转换，不能在 Widget 中拼接接口地址。

服务器媒体使用 `MediaItem` 与 `PlaybackMediaSource`；本地、SAF 和远程文件来源使用 `MediaSource`。`MediaResourceRef` 只能由其来源解释。SMB/WebDAV 通过带随机令牌的本机 Range 代理播放，相关 lease 在解析失败、路由退出或来源销毁时幂等释放。Web 不提供 SMB socket 与本机代理能力。

## 播放运行时

服务器媒体必须先请求 `PlaybackInfo`，由 `PlaybackResolver` 选择 Direct Play、Direct Stream 或 Transcode。`PlaybackTarget` 保存地址、请求头、轨道、续播位置和播放会话标识，播放页不自行重建这些信息。

- Android 默认使用 Media3，可选择 MPV 或 MDK；Cast 通过原生桥接接管远端播放。
- Windows 默认使用 MediaKit/libmpv，也可选择 MDK 或交接给受管外部 mpv；独立播放窗口重挂载同一 Flutter View。
- Web 使用浏览器媒体能力，不承诺原生平台的容器和编解码覆盖。

切换媒体源、码率或字幕烧录策略时重新协商播放目标；部分交互会先协商以便失败时保留旧播放，但不会预先创建并等待新播放器就绪。切换内核可能先停止旧播放，再协商目标。Media3 停止命令携带页面和播放会话标识，原生层仅释放匹配的播放器；播放上报和服务器转码清理仍是独立的异步操作，跨会话竞态需要另外处理。播放进度按播放会话上报，不能把旧会话状态写入新媒体。

MDK 通过本地维护的 fvp 适配器接入，复用公共轨道、快照、命令和服务端会话上报。
Android 的 NativePlaybackBridge 只负责系统媒体会话、音频焦点和画中画，不再重复上报服务器进度。
MDK 的原生依赖固定为 v0.32.0，构建下载成功后可使用本地缓存；SDK 和二进制不属于源码提交。

## 存储与安全

- Android 会话保存在 `server_sessions_v2.json`，偏好和凭据保存在 `cove_private_storage.json`；二者位于应用私有且禁止系统备份的目录，不依赖 Android Keystore。
- Android 不迁移测试版安全存储和 v1 服务器会话。离线下载元数据使用应用私有 `SharedPreferences`，不进入备份或日志。
- Windows 默认使用系统安全存储；便携模式在 `userdata/` 中使用与当前 Windows 用户和设备绑定的 DPAPI 存储。
- WebDAV 手动备份可独立选择应用偏好、弹幕设置、服务器会话、服务器观看记录、网络代理、AI 字幕服务和 Trakt 授权与关注；后三项含认证凭据，默认不选且只能从加密备份恢复。Trakt 旧刷新令牌可能已轮换，恢复后可能需要重新登录；AI 字幕用量计数不迁移。新版文档记录所选偏好键，恢复时与设备当前未选中偏好合并。备份正文使用随机盐、PBKDF2-HMAC-SHA256（600000 次）从已保存的 WebDAV 密码派生 AES-256-GCM 密钥；密码为空时拒绝备份，不退回明文。恢复时先用当前 WebDAV 密码解密，认证失败后可输入更换前的密码；密码不写入备份文件。WebDAV 服务端本身掌握登录密码，因此这不能替代独立口令提供的服务端零知识保护。历史默认最多保留最近 10 份，也可仅保留最新一份；轮转时原样保存旧备份。仅支持当前格式的加密 WebDAV 备份，解密后校验版本并确认，按备份实际内容恢复，跨偏好、代理、AI 服务、Trakt、会话与服务器播放历史的提交失败时按原快照逆序回滚。本地偏好导出是独立的不加密、无会话、代理及服务凭据的格式；自动同步只处理固定白名单内的偏好。媒体 WebDAV 与备份 WebDAV 使用独立配置。
- 按服务配置的 HTTP/SOCKS5 代理作用于 `CoveNetworkSecurity` 共享 HTTP 客户端，局域网直连与域名规则在发起请求前生效。Android Media3 视频流使用同一媒体服务器 HTTP 代理路由，并逐次按重定向目标选路；MPV 在打开 HTTP(S) 媒体前按入口地址选择 HTTP 代理，后续跨域重定向仍沿用该代理。SOCKS5 通过 TCP 连接工厂接管共享客户端请求，不接管 Media3、MPV 等原生播放内核的视频流。Web 浏览器不使用此原生 SOCKS5 路由。
- 诊断中心的主动网络检查按网络状态、地址解析、连接、认证和媒体接口分阶段执行，只输出阶段状态、耗时和脱敏建议。
- `CoveAppConfig` 只读取编译常量；本地配置文件不是运行时资源，客户端内密钥仍不能视为秘密。
- Trakt 的“我的剧集”逐集日历登录后可显示观看进度；未登录时也可填写公开 Trakt 用户名读取追看列表。接续页的日历还可按偏好纳入媒体服务器的继续观看、最近历史及收藏剧集，分集条目通过所属剧集取得 TMDB/TVDB 身份，无有效身份时不生成播出日期。Trakt 已有分集优先；其余剧集先用 TMDB 的当周分集日期补充，查不到时按 TVDB 身份回退 TVmaze，按 TMDB 剧集 ID、季号和集号去重。TMDB 仅有日期时按“时间待定”显示，TVmaze 精确时间按本地时区显示；来源失败保留可用结果并提示。Bangumi 本周节目表中有分集日期的节目进入同一天的时间线，未核实日期的节目仍按星期展示；Bangumi 分集无精确播出时间，不与缺少共同媒体身份的 Trakt/TMDB 剧集强行合并。公开用户名和服务器来源进入主动选择的偏好备份，不进入自动偏好同步；OAuth 令牌、关注及待同步的单向已看历史由独立安全存储键保存，仅在主动选中 Trakt 加密备份类别时迁移。播放器完成事件只对具备系列 TMDB ID 和季集号的服务端剧集写入历史。

## 修改入口

| 需求 | 主要入口 |
| --- | --- |
| 登录、会话和线路 | `lib/features/servers/` |
| 媒体浏览与详情 | `lib/features/library/` |
| 播放协商 | `lib/features/player/playback_target*` |
| 播放器控制与视图 | `lib/features/player/player_page*` |
| Media3/MPV 行为 | `lib/player/` 与 Android 原生目录 |
| 偏好、备份和同步 | `lib/core/storage/` |

新增能力应落在拥有该状态和生命周期的模块；只有职责稳定且现有文件达到架构门禁时才拆分新文件。
