# kk音乐盒 (kk-music)

本地优先的 Android 音乐播放器，Flutter 实现。清新、自然、简约。

## 功能

- **后台播放**：前台服务 + MediaSession，通知栏 / 锁屏显示封面与控制，耳机线控，杀进程后可恢复队列与进度；被来电、微信语音 / 通话等打断后，对方停止播放即自动续播；只是被抢了焦点而对方没出声（如打开微信 / 地图）时保持暂停，拔出耳机时也只暂停不续播
- **本地扫描**：MediaStore 全量 + 增量扫描，支持自定义文件夹（SAF，无需「所有文件访问权限」）
- **过滤规则**：最短时长、排除文件夹（含子目录）、隐藏目录跳过
- **格式支持**：MP3 / M4A / AAC / FLAC / WAV / OGG / OPUS
- **播放模式**：列表循环 / 单曲循环 / 顺序播放 × 随机播放，支持插播、队列管理
- **歌词**：同名 .lrc（GBK/UTF-16/UTF-8 自动识别）、内嵌歌词（ID3 USLT / FLAC）、在线歌词（LRCLIB）；Android 11+ 分区存储下可在播放页一键授权歌词所在文件夹；歌词不对可**重新获取 / 在线搜索纠正 / 手动编辑**，也可对单曲关闭歌词（显示粒子动画）
- **曲库**：歌曲 / 专辑 / 歌手 / 文件夹 / 歌单，搜索、排序、收藏、播放历史；正在播放的曲目在列表中高亮，从播放页返回列表时自动定位到它（关闭弹窗 / 删除 / 切歌不会挪动列表）；列表带滚动条，切换标签页保留滚动位置与排序
- **移除与删除**：长按歌曲可「从曲库移除」（隐藏并记住，可在「设置 → 已移除的歌曲」恢复）或「删除音乐文件」（连同磁盘文件，经系统确认）
- **批量操作**：长按菜单右上角「多选」进入多选，可批量播放 / 下一首播放 / 加入队列 / 加入歌单 / 收藏 / 从曲库移除 / 删除文件（歌单内可批量移除）；系统删除确认只弹一次
- **手动添加**：手动添加音乐文件或文件夹，不受最短时长与排除文件夹规则限制（设置 → 手动添加音乐）
- **界面**：Material 3，深浅色，6 套配色可切换（雾蓝 / 暖杏 / 暮紫 / 玫瑰 / 石墨 / 苔绿）；播放页为黑胶唱片旋转 + 唱臂 + 频谱 + 模糊封面背景，歌词高亮自动滚动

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

## CI 与发布

GitHub Actions（`.github/workflows/ci.yml`）：

- push / PR / 手动触发：`dart format` 检查、`flutter analyze`、`flutter test`
- push 到 `master`、手动触发：构建 release APK（仅 `arm64-v8a`，64 位），作为本次运行的 artifact 提供
- 推送 `v*` 标签（如 `v0.1.0`）：构建并自动创建 GitHub Release，附带安装说明与变更记录

## 签名与覆盖安装

Release 包使用仓库内固定的签名密钥（`android/app/kk-music-release.jks` + `android/key.properties`，已纳入版本控制），因此 **CI 产出的每个版本都可以直接覆盖安装到旧版本之上，不需要卸载重装**，本地数据（收藏、歌单、设置、移除列表、歌词偏好）会保留。

- 从 **v0.2.2 起**签名固定；v0.2.1 及更早的 Release 用的是 CI 临时 debug 签名，升级到 v0.2.2 时需要卸载重装一次，之后都不再需要。
- 代价：密钥是公开的，任何人都能打出可覆盖安装的包。这是个人项目的取舍；若要改为私密签名，在仓库 Secrets 中配置 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`，CI 会优先使用 Secrets（建议导入同一把密钥，否则已安装用户又要重装）。
- 数据库结构变更从 v0.2.2 起采用增量迁移，不再清库。

## 应用图标

图标为黑胶唱片（深蓝渐变底 + 雾蓝光晕、黑色盘面、雾蓝标签上的白色音符），源图由脚本生成，再由 `flutter_launcher_icons` 产出各平台图标（Android 自适应图标含单色层，支持 Android 13+ 主题图标）：

```bash
python tool/gen_icons.py            # 需要 Pillow，输出到 assets/branding/
dart run flutter_launcher_icons     # 生成 mipmap-* 与 drawable-* 图标
```

## 技术栈

| 领域 | 选型 |
|---|---|
| 状态管理 | Riverpod 3 |
| 路由 | go_router |
| 数据库 | drift (SQLite) |
| 播放 | just_audio (ExoPlayer) |
| 后台播放 | audio_service + audio_session（封面经 `artCacheFile` 落盘后交给原生端） |
| 权限 | permission_handler |
| 封面取色 | palette_generator |
| 歌词编码 | enough_convert (GBK) |
| 缓存目录 | path_provider |
| 应用图标 | flutter_launcher_icons |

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
- 同名 .lrc：Android 11+ 分区存储下系统媒体库目录中的 .lrc 可能无法直接读取，此时依次尝试内嵌歌词与在线歌词；播放页会提示「授权歌词文件夹」，授权后自动重新加载。授权只持久化目录访问权限，不会把该目录加入扫描（不会产生重复曲目）
- 在线歌词来自 LRCLIB（免费、无需 key），可在设置中关闭
- Android 15+ 禁止后台且无前台服务的应用申请音频焦点，而没有焦点的后台播放会被系统静音。因此在 15+ 上暂停期间保持前台服务（通知常驻、暂停时持有唤醒锁），打断结束后的自动续播才能有声；更低版本仍是暂停即退出前台服务
- 仅实现 Android 平台。Dart 侧所有原生通道调用在缺少原生实现（如 iOS）时返回空结果而不崩溃；iOS 工程可用 `flutter create --platforms=ios --org com.kk --project-name kk_music .` 创建后接入
- 应用内「关于 → 版本」读取 APK 的 versionName / versionCode（CI 按 tag 注入，如 0.2.5 (12)）
