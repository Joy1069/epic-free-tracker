# 出包详细操作指南（Android / iOS）

> 先分清两种产物：
> - **源码工程**：`flutter_v2` 目录，不能直接装到手机上。
> - **APK**：Android 安装包，传到手机点开即可安装。
> - **IPA**：iOS 安装包，**只能在 macOS 上编译**，Windows / Linux 做不了。

---

## 一、准备工具（只做一次）

### 1.1 Flutter SDK（安卓、iOS 都要）

1. 打开 https://docs.flutter.dev/get-started/install ，下载 **stable 3.22 或更高版本**。
2. 解压到**路径没有中文、没有空格**的目录，例如：
   - Windows：`D:\dev\flutter`
   - macOS / Linux：`~/dev/flutter`
3. 把 Flutter 命令加进环境变量：
   - Windows：系统属性 → 环境变量 → Path 加入 `D:\dev\flutter\bin`
   - macOS / Linux：在 `~/.zshrc`（或 `~/.bashrc`）末尾加
     ```bash
     export PATH="$HOME/dev/flutter/bin:$PATH"
     ```
4. 新开一个终端，执行 `flutter --version`，能出版本号即安装成功。
5. 执行 `flutter doctor`，记下还缺什么。

### 1.2 Android 打包环境（出 APK 才需要）

需要 **JDK 17** 和 **Android SDK**，二选一：

**方式一：Android Studio（新手推荐，图形界面）**
1. 安装 Android Studio（自带 JDK 17 与 SDK 管理器）。
2. 打开 More Actions → SDK Manager → 勾选：
   - Android SDK Platform 36
   - Android SDK Build-Tools 36.0.0
   - Android SDK Platform-Tools
3. 回到终端执行 `flutter doctor`，看到 **Android toolchain ✓** 即可。

**方式二：命令行 SDK（不装 Studio）**
1. 下载 [cmdline-tools](https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip)，解压到 `android-sdk/cmdline-tools/latest`。
2. 安装 JDK 17（Temurin 17）并配 `JAVA_HOME`。
3. 执行：
   ```bash
   sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
   ```
4. `flutter config --android-sdk <你的 android-sdk 路径>`，再 `flutter doctor`。

### 1.3 手机调试环境（仅本地预览时）

1. 手机「设置 → 关于手机」，连续点 **版本号** 7 次，开启开发者模式。
2. 开发者选项里打开 **USB 调试**。
3. 数据线连电脑，手机弹窗点「允许」。

---

## 二、生成平台工程（首次执行一次）

工程里只有业务代码，`android/`、`ios/` 目录需要用 Flutter 生成一次，脚本已封装好：

```bash
cd flutter_v2
bash tool/setup.sh
```

Windows 用 Git Bash 或 WSL 执行；想改包名前缀：

```bash
ORG=com.yourcompany bash tool/setup.sh
```

脚本依次做了这些事（**不会改动 `lib/` 里已写好的代码**）：
1. 用 `flutter create` 生成一份干净的 Android / iOS 平台工程；
2. 把 `android/`、`ios/` 拷贝进当前项目；
3. 设置应用显示名「Epic 喜加一」；
4. 补 Android 联网权限 `INTERNET`（release 包默认没有，不加会拿不到数据）；
5. `flutter pub get` 拉依赖；
6. 用 `assets/icon/icon.png` 生成各尺寸启动图标。

> 不想用脚本时，等价的手动命令是：
> ```bash
> flutter create --platforms=android,ios --project-name epic_free --org com.yourname .
> ```

执行完确认目录里出现 `android/` 和 `ios/` 两个文件夹即可。

---

## 三、本地打 Android 包

### 3.1 拉依赖

```bash
flutter pub get
```

### 3.2 出安装包（按架构分开打包，体积更小）

```bash
flutter build apk --release --split-per-abi
```

产物在 `build/app/outputs/flutter-apk/`，共三个架构包：

| 架构 | 文件名 | 适用设备 |
| --- | --- | --- |
| arm64-v8a | `app-arm64-v8a-release.apk` | 近五年绝大多数手机（优先装这个） |
| armeabi-v7a | `app-armeabi-v7a-release.apk` | 老旧 32 位手机 |
| x86_64 | `app-x86_64-release.apk` | 模拟器 / x86 平板 |

> 不带 `--split-per-abi` 的 `flutter build apk --release` 会把三种架构打进同一个通用包，体积更大。

### 3.3 权限说明

工程清单只申请 `INTERNET`；身体传感器、动作识别（加速度计 / 陀螺仪 / 步数等）权限已在 `AndroidManifest.xml` 用 `tools:node="remove"` 显式排除，应用不读取设备动作与方向。

### 3.4 候选图标

`design/icons/` 下有三款拟物风格候选图标（A 星光礼盒 / B 手柄礼盒 / C 徽章蝴蝶结）。选定后把对应图覆盖到 `assets/icon/icon.png`，再执行：

```bash
dart run flutter_launcher_icons
flutter build apk --release --split-per-abi
```

### 3.5 装到手机

- 有线方式：手机已开 USB 调试，执行
  ```bash
  flutter install
  ```
  或
  ```bash
  adb install build/app/outputs/flutter-apk/app-release.apk
  ```
- 无线方式：把 APK 传到手机（微信/文件传输均可），点开安装，按提示允许「未知来源」。

### 3.6 边看边调（可选）

连上手机后：

```bash
flutter run
```

- 按 `r` 热重载，按 `R` 热重启；
- 改完代码再重新 `flutter build apk --release`。

---

## 四、不想装环境：GitHub Actions 云打包

1. 把 `flutter_v2` 整个目录推到 GitHub 仓库（`.gitignore` 已排除 `build/`、密钥文件）。
2. 仓库页面 → **Actions** → 选择 `build-android-apk` 工作流 → **Run workflow**。
3. 等待 5–15 分钟，进度跑完后进入该次运行页面，底部 **Artifacts** 下载 `epic-free-apk`。
4. 解压产物，里面就是 `app-release.apk`，装手机即可。

> 工作流内置 Flutter 3.24.5；与本地 SDK 版本差异不影响出包。

---

## 五、正式签名（上架 / 长期分发前才需要）

调试包（debug）每次签名都不同；正式发布必须用固定签名。

### 5.1 生成签名文件

```bash
keytool -genkey -v -keystore epicfree.jks -keyalg RSA -keysize 2048 -validity 10000 -alias epicfree
```

按提示设密码、填信息。**`epicfree.jks` 必须妥善备份，丢了就无法升级已上架的应用。**

### 5.2 写 `android/key.properties`

```properties
storeFile=epicfree.jks
storePassword=你的密码
keyAlias=epicfree
keyPassword=你的密码
```

### 5.3 在 `android/app/build.gradle` 里配置签名

```gradle
android {
    signingConfigs {
        release {
            storeFile file('../epicfree.jks')
            storePassword key.properties['storePassword']
            keyAlias key.properties['keyAlias']
            keyPassword key.properties['keyPassword']
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.release
        }
    }
}
```

### 5.4 重新打包

```bash
flutter build apk --release
```

---

## 六、iOS 打包（必须有 macOS）

### 6.1 本地 Mac 打包

1. 安装 Xcode（App Store）、Flutter、CocoaPods：
   ```bash
   brew install cocoapods
   ```
2. 进入 iOS 目录安装依赖：
   ```bash
   cd ios && pod install && cd ..
   ```
3. 用 Xcode 打开工程：
   ```bash
   open ios/Runner.xcworkspace
   ```
4. 登录 Apple ID：Xcode → Settings → Accounts → 添加账号。
5. 左侧选 `Runner` → **Signing & Capabilities**：
   - Team 选自己的个人团队；
   - Bundle Identifier 改成唯一值（如 `com.yourname.epicfree`）。
6. **真机试装**：手机插 Mac → 点左上角 Run。个人 Apple ID 签名证书 7 天有效，到期重装即可。
7. **出 IPA**：
   ```bash
   flutter build ipa --release
   ```
   产物在 `build/ios/ipa/*.ipa`。
8. **TestFlight / App Store**：需要 **Apple Developer Program（99 美元/年）**，在 App Store Connect 建好 App 后上传 IPA 提交审核。

### 6.2 没有 Mac：Codemagic 云端打包

1. 工程推到 GitHub，在 [codemagic.io](https://codemagic.io) 连接该仓库。
2. 后台添加 **App Store Connect API Key**（需要开发者账号）。
3. 打开 `codemagic.yaml`，把里面的 `bundle_identifier` 和 `your_app_store_connect_key` 改成自己的。
4. 选择 `ios-ipa` 工作流运行，产物下载 IPA。

---

## 七、常见报错对照

| 现象 | 原因 / 处理 |
| --- | --- |
| 打包报 JDK 版本错误 | AGP 需要 JDK 17，`java -version` 确认；Android Studio 自带 JBR 17 |
| release 包打开空白、无数据 | `AndroidManifest.xml` 缺 `INTERNET` 权限（`tool/setup.sh` 已自动补，手动生成时需自己加） |
| 下载 Gradle / 依赖很慢或失败 | 换网络或代理；可在 `android/settings.gradle` 配国内 Maven 镜像 |
| iOS 报 Code Signing 错误 | Bundle ID 重复，或未在 Team 里选自己的团队 |
| 图标没更新 | 重新执行 `dart run flutter_launcher_icons` |
| `flutter doctor` 提示 Android 许可证未接受 | 执行 `sdkmanager --licenses`，全部输入 `y` |

---

## 八、上架前要改的三处

| 位置 | 改什么 |
| --- | --- |
| `ORG=com.yourname bash tool/setup.sh` | 包名 / Bundle ID，必须全局唯一，上架后不能再改 |
| `pubspec.yaml` 的 `version: 1.0.0+1` | 版本号，`+` 后面是构建号，每次上传递增 |
| `assets/icon/icon.png` | 想换图标直接替换这张 1024×1024 图，再跑一次图标生成命令 |
