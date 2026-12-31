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
  epic_service.dart  Epic 免费游戏接口 + 展示规则
  home_page.dart     首页（轮播、评分条、关键词、配置要求、按钮）
  settings_page.dart 设置页（Epic 官网按钮、CPU/内存/显卡）
assets/icon/icon.png 1024 应用图标
tool/setup.sh        一键补齐 android/ ios/ 平台工程
.github/workflows/android.yml  用 GitHub 云打包 APK
codemagic.yaml       用 Codemagic 云打包 APK / IPA
```

## 一次性的准备（必须做）

工程里只有业务代码，**平台工程（android/、ios/）需要本机用 Flutter 生成一次**，脚本已封装：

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

### 方式 B：不装环境，用 GitHub 云打包（推荐给只想拿安装包的人）

1. 把整个项目推到 GitHub 仓库
2. 仓库 Actions 页 → `build-android-apk` → Run workflow
3. 跑完在该次运行页面底部下载 `epic-free-apk` 产物，里面就是 `app-release.apk`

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
| `pubspec.yaml` 的 `version: 1.0.0+1` | 版本号，`+` 后面是构建号，每次上传递增 |
| `assets/icon/icon.png` | 想换图标直接换这张 1024×1024 图，再跑 `flutter pub run flutter_launcher_icons` |

## 常见坑

- `flutter build apk` 报 JDK 版本：需要 **JDK 17**，`java -version` 先确认
- release 包打开是空白/没数据：`android/app/src/main/AndroidManifest.xml` 里缺 `INTERNET` 权限（`tool/setup.sh` 会自动补）
- iOS 图片不显示：检查是否被公司网络拦了 `media.doubao.com`；App 已只用 https，无需改 ATS
- 想换当天免费游戏的内容：改 `lib/data.dart` 里的 `kCurated`（简介、标签、评分、原价、好评差评、配置要求），或等 App 从 Epic 接口自动拿新游戏标题
