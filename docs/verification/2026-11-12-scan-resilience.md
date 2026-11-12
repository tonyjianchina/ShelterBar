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
