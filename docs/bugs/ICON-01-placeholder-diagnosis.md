# ICON-01：手动收纳项的问号图标诊断与回退提示

状态：本地跟踪项，待取得反馈环境证据；没有创建远端 issue。

已确认 `MenuBarIconPresentation.placeholder()` 使用 `questionmark`，
`ShelfViewModel.apply()` 没有可用图像时调用它。未授予屏幕录制时，
问号是现有的功能回退；图标收纳与恢复本身仍可用。

首次安装误收纳的回归测试在无录屏权限时同时复现了问号，因此两个现象可以连续出现；
停止自动收纳会避免这批未经用户选择的问号项，但并不保证以后手动收纳的每一项都有截图。

## 需要验证的场景

| 场景 | 核对点 |
| --- | --- |
| 录屏权限拒绝或撤销 | 是否按当前设计使用占位图；辅助功能和输入监控是独立权限 |
| 已授权，首次截图失败 | PID、Bundle ID、AXIdentifier、状态窗口和几何匹配是否有效 |
| 原先有缓存，后来变问号 | `index.json` 记录、PNG、摘要/格式、坏背景条过滤、稳定身份是否改变 |
| 重启后仍不重试 | `capture-failures-v1.json` 是否有该稳定身份的失败记录 |
| 显式“刷新并恢复收纳” | 是否清除该项失败记录、临时显露后重试、恢复原收纳状态 |
| 更新后权限变化 | 实际三个输入权限 gate、录屏权限、签名 designated requirement；不能由问号推断签名失败 |

## 完成条件

- 在授权且图标可捕获的环境中，显式刷新恢复真实图标，保留用户收纳选择。
- 获取失败的图标保留上一次成功图像；后台轮询不重复录屏。
- 对持续不可捕获项，评估用应用标识或明确缺图提示帮助用户识别，同时保留拖回能力。
- 在真实反馈证据到位前，不把某个 Bundle、签名或缓存故障写成确定根因。

相关现有自动测试：`engineRestoresWithoutScreenCapture`、
`engineDoesNotRepeatedlyCaptureMissingIcon`、`engineUserRefreshRecapturesMissingIcons`，
以及 `MenuBarIconDiskCacheTests.swift`。主修复说明见
[首次启动误收纳修复](../FIRST-LAUNCH-COLLECTION-FIX.md)。
