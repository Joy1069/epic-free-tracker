# Epic 喜加一（Flutter 双端 App）

Epic 每日免费游戏判断器：一屏看完免费游戏、原价、媒体评分、口碑关键词、官方配置要求，并和你在设置里填的电脑配置对比，给一句结论。

- 支持 Android / iOS（同一套代码）
- 深色单页 + 底部两个 tab（游戏 / 设置），没有消息推送
- 硬件库：266 款 CPU、169 款显卡（含同型号不同显存版本），全部内置离线
- 不登录、不保存任何 Epic 账号信息，领取只跳转 Epic 官网

**详细的图文式操作步骤见 [BUILD_GUIDE.md](./BUILD_GUIDE.md)。**

## 目录结构

```
lib/
  main.dart          入口 + 底部 tab
  data.dart          游戏内容、硬件库、结论文案、离线快照（数据都在这里，可直接改）
  judge.dart         型号模糊搜索 + 配置判定
  state.dart         配置状态与本地存储（自动保存）
  epic_service.dart  Epic 免费游戏接口 + 展示规则（多图取自 Epic keyImages）
  steam_service.dart 运行时用 Steam 补充详情（不可用时静默跳过）
  enrich_store.dart  读取预计算数据：内置包 + 启动时从 GitHub 拉最新并缓存本地
  home_page.dart     首页（轮播、评分条、关键词、配置要求、按钮）
  settings_page.dart 设置页（Epic 官网按钮、CPU/内存/显卡）
assets/icon/icon.png 1024 应用图标
assets/feed_enriched.json      预计算数据（中文名 / 配置要求 / 好评率 / 媒体评分），由 tool/enrich.dart 生成
tool/enrich.dart     构建期数据脚本：dart run tool/enrich.dart
tool/setup.sh        一键补齐 android/ ios/ 平台工程（首次生成平台工程用，日常不需要）
.github/workflows/android.yml       推 v* 标签 → 构建 + GitHub Release（挂 arm64 APK）
.github/workflows/update-data.yml   定时自动跑 enrich，有变化就提交回 main（App 打开时自动拉取）
codemagic.yaml       用 Codemagic 云打包 APK / IPA
```

## 一次性的准备（必须做）

工程里已经带有 `android/`、`ios/` 平台工程，克隆下来 `flutter pub get` 即可直接构建，**不需要**再跑下面的脚本。脚本是早期只有 `lib/` 代码时的补救工具，仅当你删掉了平台工程想重新生成时才用：

```bash
# 1) 装 Flutter 3.22+（含 Dart），并保证 flutter doctor 通过
#    https://docs.flutter.dev/get-started/install
# 2) 在项目根目录执行（默认包名 com.example，可改成自己的）
ORG=com.yourcompany bash tool/setup.sh
```

脚本会：生成平台工程 → 拷进项目 → 设置桌面显示名「Epic 喜加一」→ 补 Android 联网权限 → `flutter pub get` → 用 `assets/icon/icon.png` 生成各尺寸图标。**不会改动 lib/ 里的代码。**

## 打 Android 包（两种方式，选一种）

### 方式 A：本机（需要 Android Studio 或 Android SDK + JDK 17）

```bash
flutter run                 # 真机调试（插上手机、开 USB 调试）
flutter build apk --release # 产出 build/app/outputs/flutter-apk/app-release.apk
flutter build appbundle     # 上架 Google Play 用 .aab
```

### 方式 B：不装环境，用 GitHub 云打包（推荐）

工程已配好两个 GitHub Actions 工作流，都在仓库的 **Actions** 页面能看到：

**1）`build-android-apk`：出正式包**

- 手动：Actions → `build-android-apk` → **Run workflow** → 等约 9 分钟 → 在该次运行页面底部 **Artifacts** 下载 `epic-free-arm64-v8a-release`（zip，解压得到 apk）。手动跑不会建 Release。
- 发版（推荐）：推一个 `v` 开头的标签，自动构建并创建 **GitHub Release**，把 `epic-free-v1.0.3-arm64-v8a.apk` 直接挂在 Release 页面，手机点链接就能下载安装。

```bash
# 发版标准流程：改版本号 → 提交 → 打标签 → 推送
# 1) 把 pubspec.yaml 的 version: 1.0.4+5 改成新版本号（+ 后面构建号每次 +1）
# 2) 提交并推送 main
git add -A && git commit -m "chore: 发版 v1.0.5" && git push
# 3) 打标签并推送（这一步会触发构建 + Release）
git tag v1.0.5 && git push origin v1.0.5
```

**2）`update-free-games-data`：自动刷新限免数据（App 无需更新版本）**

- 不需要在手机上安装新版 APK：仓库是公开的，App 每次打开时会静默拉取 `main` 分支上的 `assets/feed_enriched.json`，发现比手机里的新就替换并缓存到本地。
- 数据地址（按顺序尝试，前者不通自动换后者）：
  - 主：`https://raw.githubusercontent.com/Joy1069/epic-free-tracker/main/assets/feed_enriched.json`
  - 备：`https://cdn.jsdelivr.net/gh/Joy1069/epic-free-tracker@main/assets/feed_enriched.json`
- 没网或两个地址都打不开时：继续用上次缓存的数据 → 再退回 APK 里打包的那份，这些字段不会消失。
- 定时：Epic 限免在北京时间每周四 00:00（节假日神秘游戏每天 00:00）换新。零点前 23:55、23:59 预热，零点后 00:00–00:04 每分钟连发（保证有一轮贴近 00:00 启动），随后 00:09–00:59 每 5 分钟一次，01:00 收尾；其余时间每小时兜底一次（每小时第 17 分）。新游戏上架、Epic 补图或 Steam 恢复后一般几分钟内数据就更新到 `main`。
- 时效：App 每次冷启动、从后台切回前台、下拉刷新都会重新拉远程数据并重新抓一次限免列表，所以补上的中文名 / 配置要求 / 图片不用杀进程重开就能看到。
- 预计算数据里还存了 Steam 的宣传图和最多 6 张截图（`media` 字段）：手机上实时抓不到 Steam 时（比如刚换新的凌晨）也能用这份兜底展示最多 6 张图。
- 数据有实质变化（换了免费游戏、配置要求/中文名/好评率变了）才提交回 `main`；只有好评数变化这类"纯数字变化"会被忽略，Steam 抓不到时沿用旧值。
- 想立刻刷新一次：Actions → `update-free-games-data` → Run workflow。
- 公开仓库的标准 runner 不计分钟数，这套定时任务不消耗私有仓库的 2000 分钟/月免费额度。

### 正式签名（上架或长期分发时才需要）

```bash
keytool -genkey -v -keystore ~/epic-free.jks -keyalg RSA -keysize 2048 -validity 10000 -alias epicfree
```

然后把 `android/key.properties` 和 keystore 配好（`.gitignore` 已忽略这两个文件），在 `android/app/build.gradle` 的 `signingConfigs` 里引用。

## 打 iOS 包（必须有 macOS + Xcode）

iOS 无法在 Windows/Linux 上编译，这是 Apple 的限制，不是工程问题。

```bash
# 在 macOS 上
open ios/Runner.xcworkspace     # 或用 Xcode 打开
# Xcode → Runner → Signing & Capabilities → 选自己的 Team（登录 Apple ID 即可）
flutter build ipa --release     # 产物在 build/ios/ipa/*.ipa
```

- 只在自己手机上试装：Xcode 直接 Run，免费 Apple ID 也行（证书 7 天有效，到期重装）
- 给别人装 / TestFlight / App Store：需要 **Apple Developer Program（99 美元/年）**，然后在 App Store Connect 建 App、上传 ipa、提交审核
- 不想买 Mac：用仓库里的 `codemagic.yaml`，Codemagic 有 macOS 机器，按月免费额度够个人用，仍需 Apple 开发者账号才能出正式 IPA

## 上架前要改的三处

| 位置 | 改什么 |
| --- | --- |
| `ORG=com.yourcompany bash tool/setup.sh` | 包名 / Bundle ID，必须唯一，且之后不能再改 |
| `pubspec.yaml` 的 `version: 1.0.4+5` | 版本号，`+` 后面是构建号，每次上传递增 |
| `assets/icon/icon.png` | 想换图标直接换这张 1024×1024 图，再跑 `flutter pub run flutter_launcher_icons` |

## 常见坑

- `flutter build apk` 报 JDK 版本：需要 **JDK 17**，`java -version` 先确认
- release 包打开是空白/没数据：`android/app/src/main/AndroidManifest.xml` 里缺 `INTERNET` 权限（`tool/setup.sh` 会自动补）
- iOS 图片不显示：检查是否被公司网络拦了 `media.doubao.com`；App 已只用 https，无需改 ATS
- 想换当天免费游戏的内容：改 `lib/data.dart` 里的 `kCurated`（简介、标签、评分、原价、好评差评、配置要求），或等 App 从 Epic 接口自动拿新游戏标题
