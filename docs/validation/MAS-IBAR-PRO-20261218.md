# macOS 27 沙盒菜单栏收纳复核（2026-12-18）

**目前没有可用于 ShelterBar 的 App Sandbox 后端。** iBar Pro 的商店更新和第三方隐藏测试属实，仍缺少独立安装后使用公开能力完成「收纳、恢复、打开原菜单」的证据。本次在草稿 PR #6 的 `codex/mac-app-store-packaging-20261128` 原工作树继续，基线为 `34a273996f8931c2e77b0e61fd444369d78749f0`。本次提交只有验证文档，AppStore Archive 继续由后端保护脚本拦截。 [草稿 PR #6](https://github.com/tonyjianchina/ShelterBar/pull/6)

## iBar Pro

| 证据 | 核实结果 |
| --- | --- |
| 美国和中国大陆商店页 | 两处均为付费的 Pro 版（US$9.99、¥68），显示 3.0.1、12 月 11 日，并称已找到在 macOS 27 上运行高级／聚合模式的新方法。产品说明承诺从浮窗临时恢复第三方图标并操作原菜单；更新说明仍征集图标消失和点击无响应的反馈。没有公布具体 API、签名 entitlement、安装依赖或布局文件用途。 [美国页](https://apps.apple.com/us/app/ibar-pro-menubar-control-tool/id6737150304) · [大陆页](https://apps.apple.com/cn/app/id6737150304) |
| 12 月 9 日实测 | 作者是同类产品 Tuck 的团队。其报告测试了商店版 iBar Pro 3.0.0（称 12 月 2 日发布），环境是 macOS 27.2.1（26B131）、单外屏、无刘海。测试隐藏选中的第三方图标和 Wi-Fi，退出并重开应用后保持；双箭头展开偶尔只显示空白。其持久性项目是应用 relaunch，未记录整机重启验证，也未展示 3.0.1 的原菜单结果。报告列出辅助功能和菜单栏布局文件两项授权，将后者称为 `com.apple.MenuBar.plist`，但没有 iBar Pro 的签名或按进程记录的文件访问。 [实测原文](https://usetuck.com/best-mac-menu-bar-manager-macos-27/) |
| Better365 帮助入口 | 官网文档中心和帮助页在 Ego 内出现 `net::ERR_ABORTED`。11 月 26 日帮助页的索引摘要写明「在 macOS 27 或更高版本启用 iBar 高级模式前安装 365 Helper」，提供独立 DMG。原文用名是 **iBar**，另有独立的免费 iBar 商店条目。现有证据无法把 Helper 的依赖或沙盒状态归到 Pro 3.0.0／3.0.1，也无法确认 Pro 无需助手。 [帮助入口](https://www.better365.cn/ibar/ibartool-en.html) · [免费 iBar](https://apps.apple.com/us/app/ibar-menubar-icon-control-tool/id6443843900) |

在 MacBook Pro（Mac17,2，arm64，macOS 27.0.1 / 26A434，Xcode 27.2 / 27B52）上，常用应用目录、Spotlight、安装收据及进程均未找到 iBar 或 iBar Pro。没有可用的本地应用包、签名、entitlements、链接框架及运行时文件访问证据。没有购买、安装、启动或改动竞品。

## 文件授权能解决哪一步

- **文件访问。** Apple 文档允许沙盒应用通过 `NSOpenPanel` 获取用户选择的 URL，按 `com.apple.security.files.user-selected.read-write` 取得对应读写范围，并可使用 security-scoped bookmark 保存访问。Apple 同时列出 POSIX、ACL、强制访问控制等独立限制。通用权限可用于符合条件的文件，Apple 资料未承诺这个具体系统文件在 27.0.1 或 27.2.1 可选、可持久写入或写入后可即时生效。 [Apple 沙盒文件访问](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)
- **两个文件名的证据不同。** Tuck 的对比文章把布局授权统称为 `com.apple.MenuBar.plist`，Tuck 的 Native 说明则点名 `group.com.apple.controlcenter.plist` 用于控制中心的 App 可见列表，并单独描述顺序保存和恢复功能。Thaw 同版源码也把 Control Center App List、可见性恢复和首选位置表分开。恢复可见性时，提示明确说明保留已保存的位置。本机在常用 Preferences 位置未见 `com.apple.MenuBar.plist`，见到了不同名的 `com.apple.MenuBarAgent.plist` 和 `com.apple.controlcenter.plist`。Control Center 的 group 容器以及 MenuBarAgent 的 Data 枚举返回 `Operation not permitted`，因此不能判断受保护目录内是否有相同或近似文件。 [Tuck Native](https://usetuck.com/native-menu-bar-hiding-macos-27/) · [Thaw 文件选择](https://github.com/thaw-app/Thaw/blob/758bf98012fbaefe1555aeedc930fb73333b96cc/Thaw/System/Permissions/PickedFileAccess%2BThaw.swift) · [Thaw 位置表](https://github.com/thaw-app/Thaw/blob/758bf98012fbaefe1555aeedc930fb73333b96cc/Thaw/MenuBar/Backends/MenuBarPositionStoreProvider.swift)
- **隐藏与恢复。** 调整排序或关闭系统显示，可能让图标从菜单栏消失。收纳功能还要保有单项身份、可靠恢复、退出后的恢复行为，并能在图标回来时取得用户可操作的原菜单。Tuck 的 Native Beta 明示按 App 处理，多状态项可以一起被开关，并为部分 App 保留人工点击；系统 Wi-Fi 的关闭开关也没有将图标加入收纳架。Apple 的用户手册只承诺用户在「系统设置 → 菜单栏」及控制中心进行这些操作。当前未找到 Apple 给沙盒应用公开的第三方可见性／位置管理契约。 [Tuck Native](https://usetuck.com/native-menu-bar-hiding-macos-27/) · [Apple 自定义菜单栏](https://support.apple.com/zh-cn/guide/mac-help/mchl4af84660/27/mac/27)
- **原菜单。** 选取文件只授予文件访问。没有从文件授权获得目标状态项或执行第三方菜单点击的公开接口。现有 ShelterBar 路径需要跨应用 AX 和合成事件。Apple 将辅助类应用使用 Accessibility API 列为沙盒不兼容活动；Tuck Native 同样明确要求 Accessibility。即使之后验证第三方图标可以恢复并由用户在系统菜单栏手工点击，仍需验证这一恢复是否能在同一个沙盒安装中完成，以及从收纳面板打开原菜单的既有行为。 [Apple App Sandbox](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox) · [Tuck Native](https://usetuck.com/native-menu-bar-hiding-macos-27/)

本轮的 CLI 文件观察没有授予权限或写入真实布局，未测试安全范围 URL 对该系统文件的实际读写、通知刷新或重载。直接改写未公开的系统偏好结构，即使单机能生效，仍缺少 App Review 所需的公开机制依据。Mac App Store 指南 2.4.5 和 2.5.1 约束沙盒、独立安装、公开 API 和框架用途。 [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

## 同类方案对照

| 产品 | 公开资料和适用范围 |
| --- | --- |
| Tuck Native Beta | 用户明确选取 Control Center 的 App 列表文件和授予辅助功能，开发者称可临时恢复、打开原菜单并再次隐藏。产品公开标明 Developer ID 签名及公证直装，资料没有演示相同操作在 App Sandbox 内完成。 [Native 说明](https://usetuck.com/native-menu-bar-hiding-macos-27/) |
| Thaw 3.0.0-rc.2 | 官网列出 Accessibility 和 Menu Bar Layout Access。该版本的主应用 entitlements 明文注明 `ENABLE_APP_SANDBOX` 为 NO，位置表和调用原菜单由不同模块提供。按文件授权的直装实现不能作为商店沙盒先例。 [官网](https://www.getthaw.app/) · [rc.2](https://github.com/thaw-app/Thaw/releases/tag/3.0.0-rc.2) · [主应用 entitlements](https://github.com/thaw-app/Thaw/blob/758bf98012fbaefe1555aeedc930fb73333b96cc/Thaw/Thaw.entitlements) · [原菜单模块](https://github.com/thaw-app/Thaw/blob/758bf98012fbaefe1555aeedc930fb73333b96cc/Thaw/MenuBar/Backends/MenuBarItemPresserProvider.swift) |
| Bartender 7.3.0 | 官网提供独立试用下载，确认支持 macOS 27、可免录屏使用。Tuck 的测试记录了具体布局文件授权项、辅助功能和所见结果。所查 Bartender 正式页面和说明未公布该文件的路径、写入方式或沙盒资格。 [官网](https://www.macbartender.com/Bartender7/) · [版本说明](https://www.macbartender.com/Bartender7/release_notes/) · [实测权限表](https://usetuck.com/best-mac-menu-bar-manager-macos-27/) |
| Hidden Bar | 同篇文章测得 1.13.4 按位置隐藏。该版本 GitHub 发布说明把 27 的隐藏改动标为直装版，固定版本源码只在相应编译条件下使用原生后端。当前美国商店条目仍明确称其沙盒版本在 27 无法隐藏。 [商店页](https://apps.apple.com/us/app/hidden-bar/id1452453066?mt=12) · [1.13.4](https://github.com/consolelabs/hidden/releases/tag/v1.13.4) · [固定版本源码](https://github.com/consolelabs/hidden/blob/45966562c4678062ac74bd228e18a46512780004/hidden/Features/StatusBar/Engine/MenuBarEngineFactory.swift) |

上述证据没有给出新的公开沙盒路径。11 月记录的系统考试 API、旧分隔条、AX 例外和内部 Mach 服务边界仍适用。 [上一轮复核](MAS-SANDBOX-20261128.md)

## 复核结果与继续条件

- `swift test --force-resolved-versions --no-parallel --filter 'MacAppStoreReadinessTests|MenuBarCollectionEngineTests'` 通过 46 项。增加 `-Xswiftc -DSHELTERBAR_APP_STORE` 后通过 47 项。包括首次安装保持已有及晚发现图标可见的回归。两者均为已有自动化用例，未运行已签名的沙盒应用。
- `sh -n` 保护和 Archive 脚本、`plutil -lint` 商店 entitlements 均通过。包装脚本在后端保护退出 1，直接调用 Xcode 的 AppStore 无签名 Archive 由同一保护退出 65，未生成 xcarchive 或 ShelterBar 应用可执行文件。
- 未运行竞品 GUI、系统选文件授权、真实收纳／恢复／原菜单、注销与整机重启、刘海屏或三屏测试。未修改产品代码、Archive 保护、商店配置或隐私页面，也未纳入 PR #4。
- **当前没有可执行的合规实现路径。** 如果已有商店版 iBar Pro 可供只读观察，可以在 27.2.1 或更新的测试机核对 App Store 来源、签名、entitlements、进程与助手、实际文件访问和原菜单。这一步只能补齐证据。恢复实现的条件是能指出支持日常用途的公开接口或 Apple 明确支持的方式，并在沙盒与独立安装的限制下通过真实三步验收。当前不进入打包、上传或审核阶段。

任务输出的 `REPORT.md` 与 `evidence/` 保存了网页摘录、命令结果及日志。
