# 轻轻 0.4.0 · 在自己的 iPhone 上试用

这份 iOS 工程可独立运行。Swift 负责应用窗口、离线加载、后台隐私遮挡和系统文件选择。WKWebView 从安装包内加载 0.4 的界面，记录保存在这款 App 的本地存储中。使用 iOS 16 或更新版本的 iPhone。

## 第一次安装

1. 在 Mac 上安装与手机系统兼容的 Xcode，首次启动时完成 iOS 组件安装。下载并解压整个工程。请将 `ios` 和 `www` 两个文件夹放在一起。
2. 双击 `ios/QingQing.xcodeproj`。在 Xcode → Settings → Apple Accounts 登录自己的 Apple 账户。如果只想先看模拟器，直接在顶部选一台 iPhone 模拟器，按 ⌘R 即可。
3. 连接并解锁 iPhone，按设备提示信任这台 Mac。在 Xcode 左栏选蓝色 QingQing 工程，在 TARGETS 下选 QingQing，打开 Signing & Capabilities。勾选 Automatically manage signing，在 Team 里选名字带 Personal Team 的那一项。
4. 如果 Xcode 提示 Bundle Identifier 已被占用，改成自己独有的英文标识符。第一次安装成功后记下它，续签时保持不变。
5. 在 Xcode 顶部选择自己的 iPhone，按 ⌘R。若 iPhone 提示开启开发者模式，在设置 → 隐私与安全 → 开发者模式开启，按系统提示重启并确认，再按 ⌘R。只在设备或 Xcode 中完成登录和配对，不要向其他人发送密码或验证码。

使用免费 Apple 账户在自己设备上测试时，描述文件有效期为 7 天。到期后用相同账号、团队和标识符再运行一次。提前导出备份，不要先卸载。通过 TestFlight 分发或提交 App Store 时再办理付费会员。

## 记录和备份

Safari、安卓和这个 App 的数据各自独立。要转移记录，请先从原来的轻轻导出 JSON，再在 iPhone App 右上角的设置中导入。确认记录数与最新日期。导出文件为明文，单份上限 1 MiB，建议保存在个人设备的受保护位置。

## 编译验证

从包含 `ios` 和 `www` 的目录运行 `bash ios/verify-mac.sh`，需要 Xcode 和已安装的 iOS 模拟器运行时。脚本编译未签名的 iPhone Release 构建，在新建的模拟器中安装 Debug 构建，写入一条虚构记录，退出后重开验证持久化，最后删除该临时模拟器。截图和结果在 `ios-results`。这项检查不会操作真机，也不生成可直接分发的签名安装包。

[Apple 账户与个人试用限制](https://developer.apple.com/cn/help/account/basics/about-your-developer-account/) · [Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
