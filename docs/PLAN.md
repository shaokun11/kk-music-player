# kk-music 产品与技术规划

> 本地优先（offline-first）音乐播放器 · Flutter · Android 优先（iOS 预留）
> 版本 v0.1 规划稿 · 2026-12-28

---

## 1. 产品定位

**一句话**：把手机里散落的音乐自动整理好，安静、好看地放出来，歌词跟得上。

**核心闭环**：扫描 → 过滤整理 → 曲库浏览 → 播放（后台/锁屏/耳机）→ 歌词

**v1 范围**

| 做 | 不做（v1） |
|---|---|
| 本地音乐自动扫描、增量扫描 | 在线流媒体 / 账号 / 社交 |
| 时长过滤、文件夹排除、自定义文件夹 | 云同步 / 多设备 |
| 常见格式播放（mp3/flac/wav/m4a/aac/ogg/opus） | 均衡器 / 格式转换 / 铃声剪辑 |
| 后台播放 + 通知栏 + 锁屏 + 耳机线控 | 安卓 Auto / 桌面小组件（v2） |
| LRC 歌词（含内嵌歌词、GBK 编码） | 在线歌词（v2 可选） |
| 歌单、收藏、播放历史 | 社区 / 评论 |

**设计原则**：离线优先、不打扰、少设置多默认、动效克制、信息密度低。

---

## 2. 技术选型

环境：Flutter 3.47.8 stable · Dart 3.13.7 · Android SDK 36

| 领域 | 选择 | 版本 | 理由 | 备选（未选原因） |
|---|---|---|---|---|
| 框架 | Flutter | 3.47.8 | 一套代码，iOS 后续低成本 | — |
| 状态管理 | Riverpod | 3.5.0 | 编译期安全、可测试、不依赖 BuildContext；Notifier/AsyncNotifier 表达力足够 | Bloc（模板多）、Provider（能力弱） |
| 路由 | go_router | 18.2.1 | 声明式、支持通知栏点击回跳播放页 | Navigator 1.0（堆栈难管） |
| 数据库 | drift | 2.36.0 | 类型安全 SQL、迁移、支持 isolate、可内存库单测 | Isar（维护停滞）、Hive（查询能力弱） |
| 键值设置 | shared_preferences | 2.5.6 | 轻量、跨平台 | — |
| 播放内核 | just_audio | 0.10.6 | Android 用 ExoPlayer，格式全、seek 准、支持 gapless | audioplayers（能力弱） |
| 后台/媒体会话 | audio_service | 0.18.19 | 前台服务 + MediaSession + 通知栏 + 耳机/蓝牙 + 锁屏 + Android Auto；0.18 起不再需要 background isolate | just_audio_background（通知与队列控制弱，后期迁移成本高） |
| 音频焦点 | audio_session | 0.2.4 | 来电暂停、导航 duck、拔耳机暂停 | 手写（易漏场景） |
| 权限 | permission_handler | 13.1.1 | READ_MEDIA_AUDIO / POST_NOTIFICATIONS 运行时申请 | — |
| 图标 | material_symbols_icons | 4.2960.0 | Rounded 风格，克制、统一 | lucide_icons（2023 后未更新） |
| 封面取色 | palette_generator | 0.3.3+7 | 播放页从封面取柔和主色，"自然"感的关键 | — |
| 动效 | 内置隐式动画 + flutter_animate | 4.5.2 | 轻量、可控；不引重型动画框架 | Rive/Lottie（资源重） |
| 国际化 | flutter gen-l10n + intl | 0.20.3 | 中/英，文案集中管理 | hardcode |
| 崩溃监控 | sentry_flutter | 10.10.0 | 发布前接入 | — |
| 代码规范 | very_good_analysis + GitHub Actions | — | analyze/test/build 全自动 | — |

**明确不用的包及原因**

- `on_audio_query` / `on_audio_query_pluse`：前者 2023 年后停更，后者为社区分支，维护主体不明。扫描是本项目的核心能力，改为**自研 Android MediaStore 通道**（Kotlin 约 200 行），字段、过滤、增量策略完全可控。
- `flutter_lyric`：UI 定制受限（无法做双语/词级高亮/自定义字体排版），歌词渲染自研，解析器也自研（约 150 行，可完整单测）。
- `just_audio_background`：能跑通后台，但通知栏自定义、队列语义、Android Auto 扩展都受限，迁移成本高。
- `media_store_plus` / `flutter_media_store`：2024 年后无更新。

---

## 3. 关键技术方案

### 3.1 后台播放（必须项）

```
UI(播放页/迷你条)
   │  AudioHandler 接口调用
   ▼
audio_service（前台服务 + MediaSession）
   │  持有
   ▼
just_audio（ExoPlayer）
   │  监听
   ▼
audio_session（焦点 / 打断 / becoming noisy）
```

**Android 侧配置（targetSdk 35+）**

```xml
<uses-permission android:name="android.permission.WAKE_LOCK"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.READ_MEDIA_AUDIO"/>
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>

<service
    android:name="com.ryanheise.audioservice.AudioService"
    android:foregroundServiceType="mediaPlayback"
    android:exported="true">
  <intent-filter>
    <action android:name="android.media.browse.MediaBrowserService"/>
  </intent-filter>
</service>
<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" android:exported="true">
  <intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
</receiver>
```

`MainActivity` 继承 `AudioServiceActivity`。

**行为矩阵**

| 场景 | 期望行为 |
|---|---|
| 切到后台 / 熄屏 | 继续播放，通知栏可控 |
| 任务被杀 | 通知栏可恢复（队列与进度持久化到 drift） |
| 来电 | 自动暂停，挂断后恢复（可配置） |
| 导航播报 | 短暂 duck（音量降低），播完恢复 |
| 拔耳机 / 断蓝牙 | 立即暂停（becoming noisy） |
| 耳机按键 | 单击播放/暂停，双击下一首，三击上一首 |
| 通知栏 | 封面 + 标题/歌手 + 上一首/播放/下一首，Android 13+ 可紧凑展示 |
| 国产 ROM | 设置页提供"电池优化 / 自启动"引导；首次播放后弹一次提示 |

**验收**：真机锁屏 30 分钟持续播放；蓝牙耳机按键全部生效；来电后恢复；杀进程后通知栏仍可控制。

### 3.2 音乐扫描

**双数据源，统一抽象**

```
SongSource
 ├── MediaStoreSource   ← ContentResolver 查 audio/media（主，覆盖 95% 用户）
 └── SafFolderSource    ← ACTION_OPEN_DOCUMENT_TREE + DocumentFile（自定义文件夹）
```

**MediaStore 侧（Kotlin）**

- 查询 `MediaStore.Audio.Media.EXTERNAL_CONTENT_URI`
- SQL 层预筛：`IS_MUSIC=1`、`DURATION >= min*1000`、`DATE_ADDED > lastScan`
- 返回字段：`_id, title, artist, album, album_id, track, year, duration, size, mime_type, data(path), date_modified, date_added`
- 分页游标查询，避免一次性加载过大 cursor
- 封面单独按 `album_id` 懒加载（不随列表查询返回，减少 IO）

**增量策略**

- 首次全量；之后按 `date_modified > 上次扫描时间` 增量
- 每 7 天做一次全量校准（处理外部删除/移动）
- 扫描可取消、可后台跑、带进度（已发现/已入库/已跳过）

**性能目标**：1 万首全量扫描 < 8s；增量 < 1s；列表首屏 < 300ms。

### 3.3 过滤规则（时长 / 文件夹）

**规则管线（顺序即优先级）**

```
候选集（MediaStore ∪ SAF）
  → 扩展名白名单（mp3/m4a/aac/flac/wav/ogg/opus）
  → 时长区间 [minDuration, maxDuration]
  → 隐藏目录（以 . 开头）/ .nomedia 目录
  → 排除文件夹（最长前缀匹配，递归子目录）
  → 自定义包含文件夹（覆盖排除规则）
  → 按 path 去重
  → 入库
```

**设置项**

| 设置 | 默认 | 说明 |
|---|---|---|
| 启动时自动扫描 | 开 | 后台静默增量 |
| 最短时长 | 60s | 过滤铃声/语音片段；可选 30/60/120/自定义 |
| 最长时长 | 不限 | 可选 |
| 排除文件夹 | 空 | 树形多选，支持"扫描结果里直接排除" |
| 自定义文件夹 | 空 | SAF 添加，无需"所有文件访问权限" |
| 扫描隐藏目录 | 关 | — |

> 说明：自定义文件夹走 SAF（Storage Access Framework），**不需要申请 MANAGE_EXTERNAL_STORAGE**，符合 Play 政策，也不会被国产 ROM 拦。

### 3.4 歌词

**来源优先级**

1. 音频内嵌歌词（ID3v2 `USLT` / Vorbis `LYRICS` / FLAC `UNSYNCEDLYRICS`）
2. 同目录同名 `.lrc` / `.LRC`（优先外置，便于用户自己替换）
3. 无 → 占位"暂无歌词"

**解析器（自研 LrcParser，纯 Dart，可完整单测）**

- 支持 `[mm:ss.xx]` / `[mm:ss.xxx]` / `[mm:ss]`
- 一行多时间戳、多行同时间戳
- `offset` 全局偏移、`ti/ar/al/by` 元数据
- 增强型 LRC：`[00:12.34]词<00:12.34>` 词级时间（P2 用于卡拉OK 渐变）
- 双语：同时间戳的两行自动识别为原文/译文

**编码探测（中文 lrc 高频坑）**

`UTF-8(含 BOM)` → `UTF-16LE/BE` → `GB18030` 回退，逐级尝试，非法序列立即回退。

**渲染**

- 当前行：字号 +2、全不透明、轻微放大（1.0 → 1.04）
- 非当前行：45% 透明度，向上/向下递减模糊感（用透明度而非真模糊，省性能）
- 自动滚动：spring 曲线，当前行始终居中
- 点击任意行 seek；长按复制（P2）
- 无封面/无歌词时的空状态插画

### 3.5 播放队列与播放模式

**两个正交维度**（业界主流，用户心智清晰）

- `repeatMode`: `off`（顺序播放，播完停止） / `all`（列表循环） / `one`（单曲循环）
- `shuffle`: 开 / 关

| 组合 | 行为 |
|---|---|
| off + shuffle off | 顺序播完停止 |
| all + shuffle off | 末尾回到第一首 |
| one | 结束后 seek(0) 重播 |
| shuffle on | Fisher-Yates 洗牌；"上一首"沿洗牌历史回溯；关闭后恢复原顺序 |

**队列能力**：立即播放、下一首播放、添加到队列、移除、清空、保存为歌单。
**无缝播放**：`ConcatenatingAudioSource` + `useLazyPreparation`。
**交叉淡化**：just_audio 原生不支持，v2 用双播放器实现（标记为 P2）。

### 3.6 数据模型（drift）

```
songs        id, path(UNIQUE), uri, title, artist, artist_id, album, album_id,
             track, year, duration_ms, size_bytes, mime_type,
             date_modified, scanned_at, source(mediastore|saf),
             artwork_key, is_favorite, play_count, last_played_at, is_missing
albums       id, name, artist, artwork_key, song_count
artists      id, name, artwork_key, song_count
folders      path, name, parent, song_count, is_excluded
playlists    id, name, created_at, updated_at, cover_key
playlist_songs playlist_id, song_id, position
play_history  id, song_id, played_at, position_ms
scan_state    id, last_full_scan_at, last_incremental_at
lyric_cache   song_path, source, content, updated_at
```

索引：`songs(path)`、`songs(album_id)`、`songs(last_played_at)`、`playlist_songs(playlist_id, position)`。

### 3.7 工程结构

```
lib/
  main.dart
  app/                 # 入口、路由、主题、l10n、ProviderScope
  core/
    audio/             # AudioHandler、队列、模式、焦点
    db/               # drift database、dao、migration
    platform/         # MediaStore channel、SAF
    utils/            # LrcParser、编码探测、格式化、去重
    widgets/          # 通用组件
  features/
    library/          # 曲库（歌曲/专辑/歌手/文件夹/歌单）
    player/           # 播放页、迷你条、队列
    lyrics/           # 歌词渲染与加载
    scan/             # 扫描流程、规则、进度
    settings/         # 设置
  l10n/
```

分层：`ui → (riverpod providers) → domain(services) → data(repositories) → platform`。
每个 feature 内部再分 `data/ domain/ ui/`，跨 feature 只通过 domain 接口调用。

---

## 4. UI 选型

### 4.1 设计语言

关键词：**清新 · 自然 · 简约**。参考气质：自然植物系的绿、纸张般的米白、克制的圆角与留白。

**色板**

| Token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| background | `#F7F8F4` 米白微绿 | `#12160F` 墨绿黑 | 页面底 |
| surface | `#FFFFFF` | `#1A211B` | 卡片 |
| surfaceVariant | `#EEF1EA` | `#242C26` | 分区、输入 |
| primary | `#5C8A6A` 苔绿 | `#8FC49B` | 主按钮、选中态 |
| primaryContainer | `#DCE9DE` | `#2C3A30` | 选中底、chip |
| accent | `#D9A15B` 暖沙 | `#E0B071` | 进度条、强调（少量） |
| textPrimary | `#1E2621` | `#E9EDE7` | 正文 |
| textSecondary | `#6B756E` | `#9AA79E` | 次要信息 |
| outline | `#E3E7DF` | `#2E3830` | 1px 分隔线 |

原则：大面积低饱和底色 + 一个主色 + 一个点缀色；**不用大面积渐变**，只在播放页封面后放一层极淡的径向光晕。

**字体**

- 中文：系统默认（HarmonyOS Sans / MiSans / Noto Sans CJK），不额外打包字体，保证各厂商渲染统一
- 数字（时间/进度）：等宽数字 `FontFeature.tabularFigures()`，避免跳动
- 字号阶梯：32 / 24 / 18 / 15 / 12，行高 1.45

**形状与间距**

- 圆角：卡片 20、底部弹层 28、按钮全圆（pill）、封面 16
- 栅格：4pt；页面左右边距 20
- 阴影：几乎不用投影，用 1px hairline + 极淡阴影（opacity 0.06 / blur 24）

**动效**

- 时长 200–280ms，曲线 `Curves.easeOutCubic`
- 迷你条 ↔ 全屏播放页：shared-axis（上滑 + 淡入）
- 歌词当前行：透明度 + 1.04 缩放
- 尊重"减少动态效果"系统设置

**图标**：Material Symbols Rounded，线宽 400，尺寸 24；选中态用 filled 变体。

### 4.2 组件库（自建，约 20 个）

`AppCard` `SongTile` `AlbumCard` `SectionHeader` `FilterChipBar` `SortSheet` `MiniPlayer` `SeekBar` `PlayButton` `LyricView` `EmptyState` `PermissionCard` `ScanProgressSheet` `ArtworkView` `ArtworkBackdrop` `SettingTile` `SettingSection` `SearchField` `Toast`

### 4.3 页面与导航

```
Splash/权限引导
└─ Shell（底部 3 Tab + 常驻 MiniPlayer）
   ├─ 曲库（分段：歌曲 / 专辑 / 歌手 / 文件夹 / 歌单）
   │   ├─ 搜索（全库）
   │   ├─ 专辑详情 / 歌手详情 / 歌单详情
   │   └─ 扫描管理（进度、规则入口）
   ├─ 正在播放（全屏播放页：封面 / 信息 / 歌词 / 控制 / 队列）
   └─ 设置（扫描 / 播放 / 歌词 / 关于）
```

**关键线框**

曲库页：

```
┌──────────────────────────────┐
│  9:41                 ◔ 100% │
│                              │
│  音乐库                 ⌕  ⋮ │
│  ──────────────────────────  │
│  [歌曲] 专辑  歌手  文件夹    │
│                              │
│  ▸ 共 1,286 首 · 已按时长过滤 │
│  ┌────────────────────────┐  │
│  │ ▣  晴天         周杰伦  │  │
│  │    04:29 · Jay        ⋮  │
│  ├────────────────────────┤  │
│  │ ▣  晴天 (Live)   周杰伦 │  │
│  └────────────────────────┘  │
│                              │
│  ┌────────────────────────┐  │
│  │ ▣ 封面 晴天  周杰伦  ▶ ⏭ │  │  ← MiniPlayer
│  └────────────────────────┘  │
│   音乐库      搜索      设置   │
└──────────────────────────────┘
```

播放页：

```
┌──────────────────────────────┐
│  ⌄                        ⋮  │
│      ╭──────────────╮        │
│      │              │        │
│      │    专辑封面   │        │
│      │              │        │
│      ╰──────────────╯        │
│                              │
│  晴天                        │
│  周杰伦 · Jay                 │
│                              │
│  ───────●────────────  02:14 │
│  02:14                 04:29 │
│                              │
│    ↻      ⏮      ▶      ⏭   │
│         随机 🔀    列表 ☰    │
│                              │
│  ┌── 歌词 ─────────────────┐ │
│  │      刮风这天我试过      │ │
│  │    抱着你手却分开        │ │  ← 当前行高亮
│  │   但微微缓缓慢慢淡淡    │ │
│  └─────────────────────────┘ │
└──────────────────────────────┘
```

设置页：

```
音乐库
  自动扫描            [On]
  最短时长            60 秒 >
  排除文件夹          2 个 >
  自定义文件夹        添加 >

播放
  音频焦点            [On]
  拔出耳机自动暂停     [On]
  淡入淡出            [Off]

歌词
  字号                中 >
  双语显示            [On]

关于 kk-music
```

### 4.4 深色模式与取色

- Material 3 `ColorScheme` 手工定义（不依赖 `fromSeed`，保证"清新"不被算法带偏）
- 播放页背景：封面主色 → `palette_generator` 取 2–3 个色 → 生成极淡的径向渐变叠加在 surface 上
- 深色模式不是简单反色，降低饱和度、抬高对比度

### 4.5 无障碍

- 最小点击区 48×48dp
- 支持系统字体缩放（最大 1.3× 不破版）
- 正文对比度 ≥ AA（4.5:1）
- 播放/暂停/上一首/下一首/进度条提供 semantics label
- 尊重 reduce motion

---

## 5. 实现节奏

**总工期**：15 人日（全职约 3 周；业余按每天 2h 约 7 周）

```
D1        D2-D4        D5-D7        D8-D10       D11-D13      D14-D15
M0 基建 → M1 播放内核 → M2 扫描曲库 → M3 歌词   → M4 打磨扩展 → M5 发布
```

**每个里程碑的固定节奏**

- 上午：编码（先写接口/数据模型，再写 UI）
- 下午：真机自测（Android 13 与 15 各一台，至少一台国产 ROM）
- 晚上：补单测 + `flutter analyze` + 提交
- 每周五：可运行 demo + 回顾，砍需求优先于延期

**完成的定义（DoD）**

1. 功能在真机跑通，不是只在模拟器
2. 有对应单测或 widget 测试
3. `flutter analyze` 零 warning
4. 深浅色两种模式都看过
5. 异常路径有兜底（无权限/无文件/文件损坏）

---

## 6. 里程碑

| # | 里程碑 | 内容 | 交付物 | 验收标准 | 人日 |
|---|---|---|---|---|---|
| M0 | 基建 | 工程骨架、路由、主题、l10n、drift 表、CI、lint、图标启动图 | 可运行的空壳 App | analyze 通过、CI 绿、深浅色切换正常 | 1 |
| M1 | 播放内核 + 后台 | audio_service + just_audio、队列、四种模式、通知栏、耳机、焦点、进度持久化、MiniPlayer | 能后台播放的 App | 锁屏 30min 不断、耳机按键全生效、来电恢复、杀进程可恢复 | 3 |
| M2 | 扫描 + 曲库 | MediaStore 通道、规则引擎（时长/排除/包含）、增量扫描、drift 同步、曲库五视图、搜索排序 | 完整曲库 | 1 万首 < 8s、增量 < 1s、规则实时生效、断点续扫 | 3 |
| M3 | 歌词 | LrcParser（多编码/offset/双语）、内嵌歌词提取、同名 lrc、LyricView、歌词设置 | 歌词可用的播放器 | 中文 GBK lrc 正常、点击行 seek、无歌词兜底、60fps | 3 |
| M4 | 打磨扩展 | SAF 自定义文件夹、歌单/收藏/历史、睡眠定时、动效、空状态、无障碍 | 可日常使用的版本 | 自定义文件夹无需"所有文件"权限；歌单增删改；弱网/无网可用 | 3 |
| M5 | 发布 | 应用名/图标/启动图、签名、R8、隐私政策、崩溃监控、APK/商店素材 | 可分发安装包 | 冷启动 < 1.5s、安装包 < 40MB、无崩溃 | 2 |

**M1 详细拆解（最关键）**

| 天 | 任务 |
|---|---|
| D2 | `AudioHandler` 骨架、manifest 配置、前台服务跑通、通知栏出现 |
| D3 | 队列模型 + 四种模式 + 进度持久化 + 恢复 |
| D4 | 焦点/耳机/ becoming noisy / 真机全场景验收 + 单测 |

---

## 7. 质量与工程化

**测试策略**

| 层级 | 覆盖 | 工具 |
|---|---|---|
| 单元 | LrcParser、队列/模式、过滤规则、去重、DAO、编码探测 | `flutter_test` + drift 内存库 |
| Widget | 曲库列表、播放控制、歌词滚动、设置项 | `flutter_test` + golden（主题） |
| 集成 | 扫描→播放→歌词 全链路 | `integration_test` |
| 手工 | 后台/耳机/来电/国产 ROM | 真机清单 |

覆盖率目标：domain 层 ≥ 80%，整体 ≥ 60%。

**CI（GitHub Actions）**

```
on: [push, pr]
jobs:
  check: flutter analyze && flutter test
  build: flutter build apk --debug
```

**性能指标**

| 指标 | 目标 |
|---|---|
| 冷启动 | < 1.5s（中端机） |
| 首次全量扫描（1 万首） | < 8s |
| 列表滚动 | 60fps，无 jank |
| 歌词滚动 | 60fps |
| 内存峰值 | < 200MB |
| 安装包 | < 40MB |

**真机矩阵**：Android 10 / 12 / 13 / 14 / 15，至少覆盖 MIUI、HarmonyOS、ColorOS 各一台。

---

## 8. 风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| targetSdk 35+ 前台服务合规（foregroundServiceType） | 后台播放直接崩 | M1 第一天就在 Android 14/15 真机验证，不放到最后 |
| 国产 ROM 后台限制 | 播放被杀 | 通知栏常驻 + 电池优化引导页 + 自启动引导；文档说明 |
| 第三方扫描插件停更 | 维护困难 | 自研 MediaStore 通道，接口隔离，随时可替换 |
| .lrc 编码（GBK） | 中文乱码 | 编码探测链 UTF-8→UTF-16→GB18030，单测覆盖 |
| 内嵌歌词格式差异（USLT/SYLT/Vorbis） | 部分歌没歌词 | v1 支持 USLT + Vorbis LYRICS；SYLT 词级放 P2 |
| 无缝/交叉淡化 | 听感 | gapless 用 just_audio 原生；crossfade 双播放器 P2 |
| 大曲库（>1 万） | 卡顿 | 分页 + 封面懒加载 + 降采样 + isolate |
| 文件被移动/删除 | 播放失败 | 播放失败自动跳下一首并标记 missing，下次扫描清理 |
| iOS 差异 | 后续成本 | 已用 audio_service/just_audio，文件访问走 document picker；数据层抽象 SongSource |

---

## 9. 后续版本

- **v1.1**：在线歌词（LRCLIB，免费无 key）、歌词手动搜索、睡眠定时器增强
- **v1.2**：交叉淡化、均衡器（系统 EQ 跳转）、Android Auto
- **v2.0**：iOS 版本、桌面小组件、歌单导入导出（m3u）

---

## 10. 待确认

1. 主题色是否就用"苔绿"系？还是想看雾蓝/暖杏两版对比？
2. v1 是否需要在线歌词（LRCLIB）？不需要的话能省 1 天。
3. minSdk 取 24（Android 7.0，覆盖 ~98%）还是 26？建议 24。
---

## 11. 交付记录（2026-12-28）

### 已完成

| 模块 | 状态 | 说明 |
|---|---|---|
| 工程基建 | ✅ | Flutter 3.47.8 / Dart 3.13，Riverpod 3，go_router，drift，CI 骨架 |
| 后台播放 | ✅ | audio_service 前台服务 + MediaSession + 通知栏 + 耳机；targetSdk 37 |
| 本地扫描 | ✅ | 自研 MediaStore 通道 + SAF 自定义文件夹；全量/增量；进度与结果 |
| 过滤规则 | ✅ | 最短时长、排除文件夹、隐藏目录、自定义文件夹 |
| 曲库 | ✅ | 歌曲/专辑/歌手/文件夹/歌单五视图，搜索、排序、收藏、最近播放 |
| 播放模式 | ✅ | 顺序/列表循环/单曲循环 × 随机；插播、队列增删 |
| 歌词 | ✅ | 自研 LRC 解析（UTF-8/UTF-16/GBK）、ID3 USLT/TXXX、FLAC、LRCLIB 在线歌词 |
| UI | ✅ | 苔绿主题、深浅色、封面取色渐变、歌词高亮滚动、迷你播放条 |
| 发布构建 | ✅ | R8 + 资源压缩，release APK 62.9MB（universal） |

### 验证结果

- `flutter analyze`：No issues found
- `flutter test`：16/16 通过（LRC 解析、编码探测、队列洗牌、格式化）
- `flutter build apk --debug` / `--release`：均成功
- Android 17（API 37）模拟器实测：
  - 首次授权 → 自动扫描 → 3 首入库（20 秒短音频被时长过滤掉）
  - MP3 内嵌封面、ID3 歌词正确提取并渲染（含当前行高亮与自动滚动）
  - 切后台后 MediaSession 仍为 PLAYING，通知栏显示媒体控制与波形进度条
  - 队列恢复、随机/循环切换、歌单、搜索、深色模式均正常
  - 无 FATAL EXCEPTION / SQLiteException

### 已知限制

1. 系统媒体库目录下的同名 `.lrc` 在 Android 11+ 会受分区存储限制，建议把歌词所在目录添加为「自定义文件夹」（SAF 授权后可读）。
2. 通知栏暂未显示专辑封面（`MediaItem.artUri` 未设置），显示为系统媒体样式。
3. 应用图标仍是 Flutter 默认图标，发布前需替换。
4. iOS 端代码可复用，但未创建 iOS 工程与权限配置。
5. `sqlite3_flutter_libs` 为 drift 的传递依赖且已标记 discontinued，不影响构建与运行，后续 drift 升级后自动消失。

### 构建产物

- `build/app/outputs/flutter-apk/app-debug.apk`
- `build/app/outputs/flutter-apk/app-release.apk`（62.9MB universal；使用 `--split-per-abi` 可降到约 20MB/ABI）
---

## 12. 增量交付记录（2026-12-29）

### 本次变更

| 模块 | 变更 |
|---|---|
| 配色 | 主题改为 Material 3 种子色驱动，提供 6 套可切换配色（雾蓝 / 暖杏 / 暮紫 / 玫瑰 / 石墨 / 苔绿），默认雾蓝；选择持久化到设置 |
| 播放页 | 重做为"炫酷"方向：封面高斯模糊全屏背景、黑胶唱片（播放时旋转 / 暂停时阻尼停转）、唱臂随播放状态摆动、节拍频谱条、呼吸光晕、标题跑马灯、播放/暂停图标形变、路由上滑转场 |
| 通知栏封面 | `MediaItem.artUri` + `extras['artCacheFile']`：封面字节落盘到缓存目录，Android / iOS 原生端均按该路径解码；`artDownscale` 512 控制内存 |
| 应用图标 | 脚本化生成（`tool/gen_icons.py`）深蓝渐变 + 雾蓝光晕 + 白色音符；`flutter_launcher_icons` 产出自适应图标（含 Android 13+ 单色层） |
| 歌词访问 | Android 11+ 分区存储：原生端通过已持久化的 SAF 树按 documentId 读取同名 .lrc（快速路径 + 目录遍历回退）；播放页"暂无歌词"提供「授权歌词文件夹」，选择器定位到歌曲目录，授权后自动重载。授权不加入扫描目录，避免重复曲目 |
| 平台兜底 | `MediaStoreApi` 所有通道调用在 `MissingPluginException` 时返回空结果，iOS 等未实现原生侧的平台不会崩溃 |
| CI | GitHub Actions：format/analyze/test；master 推送与手动触发构建 release APK 并上传 artifact；`v*` 标签自动创建 Release。Android gradle 支持 `key.properties` 正式签名，缺失时回退 debug 签名 |

### 验证

- `dart format --set-exit-if-changed` / `flutter analyze`：通过，No issues found
- `flutter test`：18/18 通过（新增 `ArtworkCache.fileFor` 落盘与扩展名单测）
- `flutter build apk --debug`：成功
- Android 17（API 37）模拟器实测：
  - 雾蓝主题曲库 / 播放页正常；播放态截图确认唱片旋转、频谱变化、唱臂摆动、图标形变
  - 播放后通知栏媒体卡片被系统按封面取色；设备上生成 `cache/artwork/<hash>.jpg`，MediaSession 元数据含封面 bitmap
  - 桌面图标更新为自适应图标
- GitHub Actions 首次运行：`Analyze & test` ✅、`Build Android` ✅（artifact 51 MB）；Release 仅在推送 `v*` 标签时创建

### 已知限制

1. 模拟器对 `/sdcard/Music` 下 `.lrc` 的直接读取是放行的，无法在模拟器上复现真机的分区存储限制；SAF 回退与「授权歌词文件夹」流程经过编译与逻辑审查，待真机验证
2. 频谱条为装饰性可视化（just_audio 不提供 FFT；真实频谱需要 `RECORD_AUDIO` 权限），随节拍/噪声起伏，不反映真实频率
3. iOS 仅有平台兜底，未创建工程与原生实现


---

## 13. 增量交付记录（2026-12-29 · 第二批）

### 变更

| 模块 | 变更 |
|---|---|
| 播放 | **修复随机切换重启播放**：随机/循环改为播放器原生能力（`setShuffleModeEnabled` + `shuffle()`），队列按 `shuffleIndices` 推导展示顺序；插播 / 加入队列 / 移除队列改为原地编辑（`insertAudioSource` / `addAudioSource` / `removeAudioSourceAt`），均不再重载播放列表 |
| 移除列表 | 长按「从曲库移除」→ `songs.isHidden`，所有列表 / 搜索 / 分组查询过滤隐藏曲目；「设置 → 已移除的歌曲」可逐首或全部恢复；重扫描保留隐藏状态；移除当前曲目时队列原地接续 |
| 删除文件 | 长按「删除音乐文件」→ 应用内确认 → MediaStore 条目走 `createDeleteRequest` 系统确认，SAF 文档走 `deleteDocument`（自定义文件夹授权时已改为申请写权限）；成功后清理歌单 / 历史 / 歌词缓存与偏好 |
| 手动添加 | 「选择音乐文件」多选（`ACTION_OPEN_DOCUMENT`，持久化读写权限）与「选择文件夹」（`manualFolders`），标记 `songs.isManual`，不受最短时长与排除文件夹规则限制，也不会被标记丢失；优先解析为 MediaStore 记录避免重复 |
| 歌词 | 单曲偏好表 `lyric_prefs`：关闭歌词（粒子动画视图 + 开启按钮）、固定歌词（在线搜索纠正 / 手动编辑 LRC），`重新获取` 清缓存重拉；固定歌词优先于本地 / 在线；选择或编辑后自动重新开启歌词 |
| 数据 | schema v2，**不做旧数据兼容**：结构变化时重建所有表（曲库下次启动自动重扫） |
| 其它 | 长按面板可滚动；`<unknown>` 歌手按空处理；粒子尺寸微调 |
| CI | 修复 Release 任务：`gh release create` 缺仓库上下文（无 checkout）导致失败，补充 `GH_REPO` 与 `--verify-tag` |

### 验证

- `dart format` / `flutter analyze` / `flutter test`（22/22）通过；`flutter build apk --debug` 成功
- 模拟器实测（截图见 `build/screens/`）：随机切换前后播放位置连续（00:19 → 00:21）；长按面板完整显示；移除后列表 / 队列即时更新并可恢复；手动添加 20 秒音频绕过 60 秒过滤；删除走系统确认框后磁盘文件消失；歌词关闭显示粒子，在线搜索 LRCLIB 并固定后正确渲染
- 首个 tag（v0.1.0）的 Release 任务因上述 CI 缺陷失败，check 与 Android 构建均成功

### 已知限制

1. 删除 SAF 文档需要目录的写权限，旧版本只授予了读权限的目录需重新授权后再删
2. 手动添加的文件若来自非外部存储的文档提供方，将按 SAF 形式保存（path 为 content URI），不会与 MediaStore 记录去重
3. `.lrc` 分区存储授权流程仍待真机验证（模拟器直接读取放行）


---

## 14. 增量交付记录（2026-12-29 · v0.2.1）

- 应用图标改为黑胶唱片方案：完整图标中唱片占画面约 80%；自适应前景层中唱片缩小至安全区内，背景层为深蓝渐变 + 雾蓝光晕；单色层为白色唱片剪影。生成脚本 `tool/gen_icons.py` 统一产出四张源图。
- 其余功能与 v0.2.0 相同。


---

## 15. 增量交付记录（2026-12-29 · 列表定位）

- 新增共用组件 `SongListView`（曲库"歌曲"页与专辑 / 歌手 / 文件夹 / 歌单详情页共用）：正在播放的曲目高亮（主色标题 + 波形图标）。
- 返回列表（路由或标签页重新可见）时，等转场结束后定位到当前曲目并居中；列表可见时切歌，在下一帧（迷你播放条等布局变化完成后）判断，若当前曲目不可见则滚动过去；用户正在拖动列表时不打断。
- 排查记录：`ScrollablePositionedList` 在视口变化（迷你播放条首次出现）和路由转场期间会丢失/忽略滚动位置，因此滚动必须延后到布局稳定后执行。
- 验证：模拟器 43 首列表实测，列表在顶部时返回 / 切歌均能定位到当前曲目并高亮。


---

## 16. 增量交付记录（2026-12-29 · v0.2.2）

| 问题 | 处理 |
|---|---|
| 新版本无法覆盖安装 | 根因：CI 每次用 runner 临时 debug 密钥签名，每个 Release 签名都不同（`INSTALL_FAILED_UPDATE_INCOMPATIBLE`）。改为仓库内置固定 release keystore，CI 优先使用 Secrets、否则用内置密钥；本地两次构建 + `apksigner` 验证签名一致，并实测固定签名包可互相覆盖。v0.2.1 及更早版本升级仍需卸载一次 |
| App 内版本号不变 | 「关于 → 版本」改为 `package_info_plus` 读取 versionName / versionCode（如 `0.2.2 (9)`），CI 按 tag 注入 |
| 播放列表批量操作 | `SongListView` 新增多选模式（长按面板右上角「多选」进入，点按切换，返回键退出，支持全选）；底部操作栏：播放 / 下一首播放 / 加入队列 / 加入歌单 / 收藏 / 从曲库移除 / 删除文件（歌单内为从歌单移除） |
| 提示一直显示 | 根因：SnackBar 挂在 Scaffold 上，切换页面时新 Scaffold 注册会重新展示并重置计时。改为基于根 Overlay 的 `showAppToast`（固定 3 秒自动消失、可带操作），替换全部 SnackBar |
| 删除时好时坏 | 原生改为批量协议 `deleteSongs`：MediaStore 条目合并为一次系统确认；SAF 文档优先按路径回退到 MediaStore 记录；处理中互斥；Dart 捕获 `PlatformException`；结果按 uri/path 回传，只清理真正删除成功的记录 |
| 操作后列表不刷新 | 排查所有列表：曲库 / 专辑 / 歌手 / 文件夹 / 歌单 / 已移除均为流式查询会自动刷新；搜索结果为一次性 Future，改为依赖曲库结构变化自动重查。实测批量删除与搜索页移除后列表即时刷新 |

- 验证：模拟器实测多选 → 批量删除（系统一次确认）→ 列表即时刷新、提示 3 秒后消失；搜索页移除后结果即时更新；版本显示 `0.2.2 (9)`。
- 自 v0.2.2 起数据库变更采用增量迁移，不再清库。
---

## 17. 增量交付记录（2026-12-30 · v0.2.3 列表定位与滚动条）

| 问题 | 处理 |
|---|---|
| 删除 / 移除歌曲后列表跳回正在播放的曲目 | 根因：`SongListView` 以 `ModalRoute.isCurrent` 由 false → true 判断「返回到列表」，而长按菜单等弹窗关闭时同样会触发，于是把关闭弹窗当成返回列表而定位。改为播放页收起时（收起按钮 / 返回键 / 系统返回手势，经 `PopScope`）发出 `playerPageDismissProvider` 信号，列表只监听这一信号；关闭弹窗、删除歌曲、切歌、切换标签页都不再挪动列表。定位前还会检查列表确实可见（所在路由为 current 且 TickerMode 开启），被详情页等盖住或处于后台标签页的列表不受影响 |
| 列表没有滚动条 | `SongListView` 与播放队列加 `Scrollbar`（4px 圆角，滑动时淡入、停止后淡出） |
| 切换标签页后歌曲页回到顶部、排序丢失 | `TabBarView` 默认切走即销毁页面。新增 `KeepAliveTab`：五个标签页保活，保留滚动位置与状态；未显示的页面关闭 TickerMode（暂停动画，也作为列表「是否可见」的依据） |
| 长按无触感 | 长按歌曲弹出操作面板时加 `HapticFeedback.selectionClick()` |

- 不再在「切歌」时自动滚动到当前曲目（会打断浏览）；需要定位时从播放页收起即可。
- 验证：新增 `test/song_list_view_test.dart`（从播放页返回定位；关闭弹窗 / 删除 / 切歌不挪动；被其它页面盖住时不定位；滚动条淡入）与 `test/keep_alive_tab_test.dart`（切换标签页保留滚动位置、后台页 TickerMode 关闭）；`flutter analyze` 无问题，27 个测试通过；旧实现下 4 个列表用例全部失败。
