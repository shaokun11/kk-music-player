# kk音乐盒 (kk-music)

本地优先的 Android 音乐播放器，Flutter 实现。清新、自然、简约。

## 功能

- **后台播放**：前台服务 + MediaSession，通知栏 / 锁屏 / 耳机线控，杀进程后可恢复队列与进度
- **本地扫描**：MediaStore 全量 + 增量扫描，支持自定义文件夹（SAF，无需「所有文件访问权限」）
- **过滤规则**：最短时长、排除文件夹（含子目录）、隐藏目录跳过
- **格式支持**：MP3 / M4A / AAC / FLAC / WAV / OGG / OPUS
- **播放模式**：列表循环 / 单曲循环 / 顺序播放 × 随机播放，支持插播、队列管理
- **歌词**：同名 .lrc（GBK/UTF-16/UTF-8 自动识别）、内嵌歌词（ID3 USLT / FLAC）、在线歌词（LRCLIB）
- **曲库**：歌曲 / 专辑 / 歌手 / 文件夹 / 歌单，搜索、排序、收藏、播放历史
- **界面**：Material 3，苔绿主题，深浅色，封面取色渐变，歌词自动滚动

## 环境要求

- Flutter 3.47.8（Dart 3.13）
- Android SDK 36 / 37（Android 17）
- JDK 17

## 运行

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

## 构建

```bash
flutter build apk --debug
flutter build apk --release
```

## 技术栈

| 领域 | 选型 |
|---|---|
| 状态管理 | Riverpod 3 |
| 路由 | go_router |
| 数据库 | drift (SQLite) |
| 播放 | just_audio (ExoPlayer) |
| 后台播放 | audio_service + audio_session |
| 权限 | permission_handler |
| 封面取色 | palette_generator |
| 歌词编码 | enough_convert (GBK) |

## 目录结构

```
lib/
  app/        # 入口、路由、主题、底部导航
  core/       # 音频、数据库、歌词、平台通道、设置、通用组件
  features/   # 曲库、播放、歌词、搜索、扫描、设置
android/
  app/src/main/kotlin/.../MainActivity.kt  # MediaStore / SAF 通道
```

## 说明与限制

- 首次启动需要授予「音乐和音频」权限；Android 13+ 还会请求通知权限
- 自定义文件夹通过系统文件选择器授权，删除文件夹后需重新授权
- 同名 .lrc 在系统媒体库目录下可能因分区存储限制读取失败，此时会依次尝试内嵌歌词与在线歌词
- 在线歌词来自 LRCLIB（免费、无需 key），可在设置中关闭
- 当前仅实现 Android 平台；代码未使用 Android 专有 UI，iOS 可后续接入