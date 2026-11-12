# Inventory scan resilience — 2026-11-12

## Scope and baseline

- Based on `a777457` (QQ Music shelf-icon fix), in the isolated
  `codex/dot-quality-20261112` worktree.
- The original checkout and `/Applications/ShelterBar.app` were not changed.
- No remote push, release, permission change or real third-party icon movement.

## Fixed

1. **Expired background scans accumulated behind an unresponsive application.**
   A watchdog could return while the synchronous Accessibility scan was still
   blocked, allowing later refreshes to queue more scans with expired deadlines.
   Keep a lock-protected in-flight slot until the real scan exits. While it is
   occupied, refreshes keep the cached inventory and do not queue work. The next
   refresh after recovery performs a fresh scan.
2. **Permission loss during a scan could repopulate actionable icons.**
   Recheck Accessibility trust before publishing the asynchronous result. If
   trust has been revoked, clear cached/actionable entries through the existing
   permission-loss path.

## Verification

- Two regression tests were added first. Against the original implementation,
  they reproduced six queued scans instead of one, and stale actionable items
  after permission revocation (five failed assertions in total).
- Focused regression run: 3 tests passed, including the existing watchdog-budget
  test and both new cases.
- Full final regression: `swift test --force-resolved-versions --no-parallel`:
  210 app tests + 32 core tests passed (242 total).
- One earlier full run hit the existing 150 ms wall-clock threshold in
  `inventoryBudgetCapsUncooperativeSource` at 207 ms under concurrent suite load.
  The focused rerun and subsequent full run passed; its threshold was not relaxed.
- `git diff --check`: passed.
- Isolated release app build: passed with local ad-hoc signing; `plutil`, arm64
  architecture validation and `codesign --verify --strict` passed. Artifact:
  `dist/ShelterBar.app`. It is a test build, not a signed/public release.
  Bundle metadata remains 0.5.14 (38), matching the source baseline.

## Remaining acceptance

These changes are covered by deterministic blocked-source and permission-state
fixtures, not live third-party UI sessions. Real menu opening, dragging,
notch/multi-display interaction and permission prompts were not exercised. The
production installed app was not restarted or replaced.

## Follow-up: native Mac run (2026-11-12)

- Launched the worktree's actual release app through native app control. Process listing confirmed the executable under this worktree's `dist/ShelterBar.app`, not merely the installed copy.
- The live shelf appeared with `收纳栏，0 个图标`, `授予输入权限`, and `打开设置`. No permission was granted, revoked, or bypassed.
- Opened the real shelf More menu and selected `刷新并恢复收纳`. The menu closed and the permission-gated empty shelf remained. This checks startup and the denied-permission UI, not a successful real inventory scan or a mid-scan permission revocation.
- The real More menu also showed `更新失败，点击重试`. Did not retry or install updates.
- A first inspection later returned `App quit`; both installed and test processes were absent at that point. No quit action had been issued, and no ShelterBar crash report was found. Cause remains unknown.
- Relaunched the test app; after refresh, screenshot/AX requests timed out. A native 1-second `sample` showed its main thread waiting normally in the AppKit event loop, so these timeouts do not establish an app deadlock.
- Hardware inventory confirmed three online non-mirrored displays: built-in 1512×982 logical, H27P6S 1920×1080 logical, DELL U2414H 1920×1080. Cross-display drag/placement was not verified because the test app lacks input permission and native inspection became unreliable.
- Actual AX scan timeout recovery, permission revocation during a live scan, and third-party icon drag remain unverified on real UI. Existing deterministic tests cover the first two behaviors, but are not claimed as real-icon acceptance.
- Restored the installed app via `/Applications/ShelterBar.app`; confirmed its process running. Terminated only the worktree test process and confirmed no test process remained. Did not replace the installed application or alter macOS security settings.

To finish real-icon acceptance, the owner must authorize the test build's needed macOS input/accessibility permissions (and screen recording if icon rendering requires it), then permit a temporary permission-revocation test. Existing installation permissions do not currently make this ad-hoc test build operational.
