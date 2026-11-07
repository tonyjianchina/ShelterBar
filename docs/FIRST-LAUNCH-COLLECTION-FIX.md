# 首次启动误收纳修复说明

- 原开发分支：`feature/no-auto-shelter-on-first-launch`（已整合并清理）
- 基线：`dbd19bf`（v0.5.14 / build 38）
- 状态：已合入 `main`（`42e2e87`）；当前本地安装包为 v0.5.15 / Build 40，尚未发布或修改官网。

## 根因与触发条件

`ShelfViewModel.collectedIDs` 从 UserDefaults 的 `shelf.collectedItems` 读取，
缺失时本来就返回空集合，再合并本次会话中没有稳定身份的手动收纳项。
没有预置第三方收纳名单，也没有根据首次运行 flag 初始化收纳列表。
`StatusBarController` 注册的默认值只涉及收纳边界的位置。

误收纳发生在库存协调阶段：

1. `StatusBarController.beginPermissionOnboarding()` 在启动或授权后触发协调；
   打开收纳栏、15 秒轮询、应用启动/退出和显示器变化也会触发扫描。
2. `ShelfViewModel.reload()` 默认最多等待 750 ms，`ShelfInventoryScanner` 超时会返回
   空的不完整结果，真实 AX 数据源也可能返回部分库存。
3. `MenuBarCollectionEngine.reconcile()` 用第一次可观察到的位置集合初始化
   `knownItemIDs`，即使这轮库存为空或不完整，也设置 `didSeedInventory = true`。
   当时没有可观察位置的 AX 项，同样没有被纳入这份种子库存。
4. 后续扫描看到的存量图标因不在 `knownItemIDs` 中，被判为“新增”。引擎原先
   固定传入 `newItemPolicy: .collect`；`MenuBarReconciliation.plan()` 把这些可移动项
   加入 `desiredCollectedIDs` / `adoptedCollectedIDs`，生成收纳动作。
5. 引擎执行布局、折叠隐藏区，成功后通过 `model.setCollected(true, id:)`
   把稳定身份写入 `shelf.collectedItems`。因而首次扫描漏掉的图标越多，后续越像批量吞图标；
   非稳定身份也会被收纳进当前会话，但不会跨重启保存。

即使首轮扫描完整，运行期间新出现的图标原来也会自动收纳，因此只在 `.launch`
分支跳过一次并不能解决问题。`git blame` 显示 `.collect` 策略早于 v0.5.14；
这次安装暴露了已有行为，不能仅由反馈版本认定为打包或签名回归。

macOS 27 的 `MenuBarAgentVisibilityController` 初始隐藏集合为空；
`apply(hidden:)` 在集合为空时直接解除限制，不创建隐藏白名单。
本次定位到的自动收纳入口是上述协调策略。

## 修复与数据兼容

引擎统一改用 `.keepVisible`。库存发现只更新可管理图标，收纳新增项需要用户明确拖入。
启动、授权后重扫、轮询、打开、手动刷新和屏幕变化均遵循相同规则。

- 配置不存在或保存为空时，保持空收纳栏，不写入自动发现的图标，不折叠隐藏区。
- 已保存的收纳项照常恢复；未运行应用的保存项、顺序、固定状态继续保留。
- 新应用和重新出现的 AX 项保持顶部可见；未保存但落在隐藏侧的可移动项恢复为常驻。
- 手动拖入、拖回、菜单借位、失败恢复和旧版图标缓存机制继续使用原有路径。
- 没有清空或重命名偏好键，没有数据迁移，也没有新增首次运行 flag。

旧版本已经自动写入的收纳项与手动收纳项使用相同格式，无法可靠区分来源。
本修复不会擅自清空这些记录；受影响用户需要把不想收纳的图标拖回顶部。

## 「?」图标

`MenuBarIconPresentation.placeholder()` 明确使用 SF Symbol `questionmark`。
`ShelfViewModel.apply()` 在没有可用内存截图或磁盘缓存时使用它；屏幕录制未授权时
也走这一回退。这不表示缺少 Bundle ID，更不能单凭问号认定签名有问题。

权限未授予、严格窗口匹配失败、首次隐藏前未取得有效截图、损坏/被拒绝的缓存，
都可能让该项没有图像。稳定身份的失败记录保存在
`IconCache/capture-failures-v1.json`，用于避免后台反复录屏；显式
“刷新并恢复收纳”会清除相关失败记录并给缺图项一次重试机会。
本次未取得反馈用户的权限和缓存证据，无法断定其具体缺图原因。
详细后续项见 [ICON-01](bugs/ICON-01-placeholder-diagnosis.md)。

## 已运行的验证

环境：Apple Silicon，macOS 27.0.1（26A434），Swift 6.4.2。

修复前已运行最小回归：

```sh
swift test --force-resolved-versions --jobs 2 --filter engineFirstLaunchKeepsLateInitialInventoryVisible
```

空首轮库存、随后一个可见图标的场景中，配置缺失和保存空数组两种输入均失败：
输出 `已自动收纳 1 个新增图标。`，`driver.moves` 包含 `.collected`，
折叠次数为 1，收纳键被写成 `["vpn"]`，模型中的图像是 `questionmark`。
最小回归运行约 0.07 秒，确定性复现了误收纳、持久化和问号回退。

随后扩展为三枚图标、空/部分/完整首轮扫描、四种后续协调触发以及重启。
修复前扩展回归同样失败；修复后通过，且不创建原本不存在的收纳键。

```sh
swift test --force-resolved-versions --jobs 2
SHELTERBAR_CODESIGN_IDENTITY='ShelterBar Self-Signed' ./scripts/build-app.sh
git diff --check
```

- 完整自动回归：187 项应用测试 + 32 项核心测试 = **219 项通过**。
- 包括延迟授权、不完整库存、升级保留、未运行保存项、手动收纳后出现新应用、
  拖回后轮询/重启仍为空、无录屏权限恢复、缓存失败抑制和显式刷新重试。
- 本地 debug App 构建通过，Info.plist 校验通过，arm64 架构检查及严格签名检查通过；
  使用现有 `ShelterBar Self-Signed` 证书，designated requirement 的 leaf SHA-1
  为 `abcd7a5b7b4ff47f6e6448fab665faf8f0c5f910`。
- 自动测试使用独立 UserDefaults suite 和模拟布局驱动器。以上不等于在真实首次安装
  账户完成了第三方图标的拖入/拖回或 ScreenCaptureKit 端到端验收。

## 待执行的真机验收步骤

1. 在没有 ShelterBar 历史配置的独立测试账户，预先运行至少三个带菜单栏图标的应用。
   启动本地构建并完成正常权限引导；首次收纳栏应为空，第三方图标继续可见。
2. 保持收纳栏打开至少 30 秒，期间启动另一带菜单栏图标的应用；再依次打开/关闭收纳栏、
   选择“刷新并恢复收纳”、切换显示器。所有未拖入图标应继续可见。
3. 退出重开 ShelterBar，收纳栏仍为空。分别覆盖拒绝录屏和允许录屏两种状态。
4. 手动拖入一枚图标，确认只收纳该项；再启动一个带菜单栏图标的应用并等待轮询，
   新项仍在顶部。重启后只恢复手动收纳项；把它拖回后，再重启应保持空列表。
5. 在已有手动配置的独立测试账户覆盖运行修复构建：收纳选择、顺序和固定状态保留；
   暂时未运行应用的保存项不丢失，应用重开后恢复，其他图标不被新增收纳。
6. 对手动收纳的问号项按 ICON-01 采集权限、身份、缓存命中/失败及显式刷新结果，
   区分缺图与实际收纳行为。

## 发布建议

建议确认验收后发 **v0.5.15** 补丁版本。本分支没有修改版本号、release 资产、
自动更新源或官网；尚未发布。当前变更可直接作为修复 PR 的说明。
