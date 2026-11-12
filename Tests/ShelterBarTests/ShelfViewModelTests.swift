import AppKit
import ApplicationServices
import Testing
import ShelterBarCore
@testable import ShelterBar

private final class FixtureSource: ShelfItemSource, @unchecked Sendable {
    var entries: [ShelfItem] = []
    var isComplete = true
    func items(deadline: ContinuousClock.Instant) -> ShelfItemScanResult {
        ShelfItemScanResult(items: entries, isComplete: isComplete)
    }
}

private final class SlowFixtureSource: ShelfItemSource, @unchecked Sendable {
    var entries: [ShelfItem] = []
    var delay: TimeInterval = 0
    private(set) var calls = 0
    private(set) var scannedOnMainThread = false

    func items(deadline: ContinuousClock.Instant) -> ShelfItemScanResult {
        calls += 1
        scannedOnMainThread = Thread.isMainThread
        Thread.sleep(forTimeInterval: delay)
        return ShelfItemScanResult(items: entries, isComplete: true)
    }
}

/// Allows watchdog tests to hold a single AX walk without relying on sleep timing.
private final class BlockedFixtureSource: ShelfItemSource, @unchecked Sendable {
    private let condition = NSCondition()
    private var blocked = true
    private var callCount = 0
    private var finishCount = 0
    let entries: [ShelfItem]

    init(entries: [ShelfItem]) { self.entries = entries }
    var calls: Int { condition.withLock { callCount } }
    var finished: Int { condition.withLock { finishCount } }

    func release() {
        condition.lock()
        blocked = false
        condition.broadcast()
        condition.unlock()
    }

    func items(deadline: ContinuousClock.Instant) -> ShelfItemScanResult {
        condition.lock()
        callCount += 1
        let safetyDeadline = Date().addingTimeInterval(2)
        while blocked {
            if !condition.wait(until: safetyDeadline) { break }
        }
        finishCount += 1
        condition.unlock()
        return ShelfItemScanResult(items: entries, isComplete: true)
    }
}

private struct DeadlineFixtureSource: ShelfItemSource {
    let entries: [ShelfItem]

    func items(deadline: ContinuousClock.Instant) -> ShelfItemScanResult {
        // A synchronous AX request that began before the deadline may return
        // shortly after it. It still contains the inventory already gathered.
        let remaining = ContinuousClock.now.duration(to: deadline) + .milliseconds(20)
        let parts = remaining.components
        Thread.sleep(forTimeInterval: max(0, Double(parts.seconds) + Double(parts.attoseconds) / 1e18))
        return ShelfItemScanResult(items: entries, isComplete: false)
    }
}

@Test("the shelf permission button keeps Settings closed and shows manual guidance")
@MainActor
func shelfInputPermissionButtonShowsFallbackGuidance() {
    let model = ShelfViewModel(source: FixtureSource(), isTrusted: { false })
    model.hasAccessibilityPermission = false
    var settingsAttempts = 0
    let operations = AccessibilityPermission.RequestOperations(
        requestAccessibility: {}, canListen: { false }, requestListening: { false },
        canPost: { false }, requestPosting: { false }, isGranted: { false },
        openSettings: { settingsAttempts += 1; return false }
    )
    let coordinator = PermissionOnboardingCoordinator(
        accessibilityGranted: { false }, screenCaptureGranted: { false },
        requestAccessibility: {
            model.inputPermissionHint = AccessibilityPermission.request(using: operations).guidance
        },
        requestScreenCapture: { Issue.record("Missing input access must not advance to recording") }
    )
    model.onPermissionRequest = { coordinator.requestAccessibility() }
    #expect(coordinator.advance() == .requestAccessibility)
    #expect(settingsAttempts == 0)
    model.requestAccessibilityPermission()
    model.refresh()
    #expect(settingsAttempts == 0)
    #expect(model.inputPermissionGuidance.contains("权限弹窗"))
    #expect(model.inputPermissionGuidance.contains("打开设置"))
    #expect(!model.hasAccessibilityPermission)
}

@MainActor
private func fixture(_ id: String, hidden: Bool = false, stable: Bool = true) -> ShelfItem {
    ShelfItem(
        id: id, title: id, icon: NSImage(), application: nil,
        menuBarReference: MenuBarItemReference(
            pid: getpid(), element: AXUIElementCreateApplication(getpid()),
            frame: CGRect(x: hidden ? -1 : 900, y: hidden ? 980 : 5, width: 24, height: 24)
        ),
        hasPersistentIdentity: stable
    )
}

@Test("cached shelf presentation does not wait for a slow inventory scan")
@MainActor
func cachedShelfPresentationDoesNotWaitForSlowScan() async {
    let source = SlowFixtureSource()
    source.entries = [fixture("sync")]
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    await model.reload()
    source.delay = 0.2

    let started = ContinuousClock.now
    model.refresh()
    let elapsed = started.duration(to: .now)

    #expect(elapsed < .milliseconds(50))
    #expect(!source.scannedOnMainThread)
    #expect(model.residentItems.map(\.id) == ["sync"])
}

@Test("overlapping inventory requests share one serial AX scan")
@MainActor
func overlappingInventoryRequestsCoalesce() async {
    let source = SlowFixtureSource()
    source.entries = [fixture("sync")]
    source.delay = 0.1
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })

    let first = Task { @MainActor in await model.reload() }
    let second = Task { @MainActor in await model.reload() }
    await first.value
    await second.value

    #expect(source.calls == 1)
    #expect(model.residentItems.map(\.id) == ["sync"])
}

@Test("a budget-limited scan keeps live cached items until a complete scan removes them")
@MainActor
func incompleteInventoryScanPreservesLiveCache() async {
    let source = FixtureSource()
    source.entries = [fixture("a"), fixture("b")]
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    await model.reload()

    source.entries = [fixture("a")]
    source.isComplete = false
    await model.reload()
    #expect(Set(model.residentItems.map(\.id)) == ["a", "b"])

    source.isComplete = true
    await model.reload()
    #expect(model.residentItems.map(\.id) == ["a"])
}

@Test("the operation-level inventory budget caps an uncooperative source")
@MainActor
func inventoryBudgetCapsUncooperativeSource() async {
    let source = SlowFixtureSource()
    source.entries = [fixture("sync")]
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    await model.reload()
    source.delay = 0.2

    let started = ContinuousClock.now
    await model.reload(budget: .milliseconds(20))

    #expect(started.duration(to: .now) < .milliseconds(150))
    #expect(model.residentItems.map(\.id) == ["sync"])
}

@Test("a final bounded AX request does not discard the entire partial inventory at the watchdog deadline")
@MainActor
func inventoryKeepsPartialResultsBeforeWatchdog() async {
    let source = DeadlineFixtureSource(entries: [fixture("qq")])
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    await model.reload(budget: .milliseconds(200))
    #expect(model.residentItems.map(\.id) == ["qq"])
}

@Test("a saved collected icon still visible on top must not be duplicated in the shelf")
@MainActor
func visibleCollectedItemIsNotDuplicated() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["sync"], forKey: "shelf.collectedItems")
    let source = FixtureSource()
    source.entries = [fixture("sync")]
    let model = ShelfViewModel(source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 })
    await model.reload()
    #expect(model.items.isEmpty)
    #expect(model.residentItems.map(\.id) == ["sync"])
    source.entries = [fixture("sync", hidden: true)]
    await model.reload()
    #expect(model.items.map(\.id) == ["sync"])
    #expect(model.residentItems.isEmpty)
}

@Test("MenuBarAgent removing sheltered items from AX still leaves the saved collection on the shelf")
@MainActor
func shelteredItemsRemainAfterCompleteScanDropsThem() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let ids = [
        "ax:com.example.shadowrocket:main",
        "ax:com.example.codex:main",
        "ax:com.example.wechat:main",
    ]
    defaults.set(ids, forKey: "shelf.collectedItems")
    let source = FixtureSource()
    // Stale on-screen frames: MenuBarAgent hides the pixels but the last AX
    // rectangle still sits on the menu bar. A later complete scan omits them.
    source.entries = ids.map { fixture($0) } + [fixture("resident")]
    let model = ShelfViewModel(
        source: source,
        defaults: defaults,
        isTrusted: { true },
        isVisible: { $0.minY < 30 },
        isLogicallyHidden: { _ in true }
    )
    await model.reload()
    #expect(model.items.map(\.id) == ids.sorted())
    #expect(model.residentItems.isEmpty)

    source.entries = []
    for item in model.allItems { item.menuBarReference.currentFrameReader = { nil } }
    await model.reload()

    #expect(model.items.map(\.id) == ids.sorted())
    #expect(model.residentItems.isEmpty)
    #expect(model.item(withID: "resident") == nil)
}

@Test("an off-screen sheltered item omitted by a complete scan stays listed without MenuBarAgent state")
@MainActor
func offScreenShelteredItemSurvivesAXRemoval() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["sync"], forKey: "shelf.collectedItems")
    let source = FixtureSource()
    source.entries = [fixture("sync", hidden: true)]
    let model = ShelfViewModel(
        source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 }
    )
    await model.reload()
    #expect(model.items.map(\.id) == ["sync"])

    source.entries = []
    model.item(withID: "sync")?.menuBarReference.currentFrameReader = { nil }
    await model.reload()
    #expect(model.items.map(\.id) == ["sync"])
    #expect(model.residentItems.isEmpty)
}

@Test("a MenuBarAgent-hidden item appears in the shelf even while AX reports its stale top-bar frame")
@MainActor
func logicallyHiddenItemOverridesStaleAXFrame() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["sync"], forKey: "shelf.collectedItems")
    let source = FixtureSource()
    source.entries = [fixture("sync")]
    var hidden = true
    let model = ShelfViewModel(
        source: source,
        defaults: defaults,
        isTrusted: { true },
        isVisible: { $0.minY < 30 },
        isLogicallyHidden: { _ in hidden }
    )

    await model.reload()
    #expect(model.items.map(\.id) == ["sync"])
    #expect(model.residentItems.isEmpty)

    hidden = false
    model.refresh()
    #expect(model.items.isEmpty)
    #expect(model.residentItems.map(\.id) == ["sync"])
}

@Test("anonymous multi-item identities are collected only for the current session")
@MainActor
func ambiguousIdentityIsNotPersisted() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let source = FixtureSource()
    source.entries = [fixture("session-123", hidden: true, stable: false)]
    let model = ShelfViewModel(source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 })
    await model.reload()
    model.setCollected(true, id: "session-123")
    model.refresh()
    #expect(model.items.map(\.id) == ["session-123"])
    #expect(defaults.stringArray(forKey: "shelf.collectedItems") == [])
}

@Test("revoking permission clears draggable items")
@MainActor
func permissionRevocationClearsItems() async {
    let source = FixtureSource()
    source.entries = [fixture("sync")]
    var granted = true
    let model = ShelfViewModel(source: source, isTrusted: { granted }, isVisible: { $0.minY < 30 })
    await model.reload()
    #expect(model.residentItems.count == 1)
    granted = false
    model.refresh()
    #expect(model.items.isEmpty && model.residentItems.isEmpty)
    #expect(!model.hasAccessibilityPermission)
}

@Test("a sheltered item with no captured glyph shows the owning app icon")
@MainActor
func shelteredItemWithoutCaptureUsesApplicationIcon() async throws {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let id = "ax:com.tencent.QQMusicMac:main"
    defaults.set([id], forKey: "shelf.collectedItems")
    _ = NSApplication.shared
    let app = NSRunningApplication.current
    let source = FixtureSource()
    source.entries = [ShelfItem(
        id: id, title: "QQ音乐", icon: NSImage(), application: app,
        menuBarReference: MenuBarItemReference(
            pid: app.processIdentifier, element: AXUIElementCreateApplication(app.processIdentifier),
            frame: CGRect(x: 1028, y: 5.5, width: 150, height: 22)
        )
    )]
    let model = ShelfViewModel(
        source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minX >= 0 },
        isLogicallyHidden: { $0.id == id }
    )
    model.hasScreenCapturePermission = true
    await model.reload()

    let shown = try #require(model.items.first)
    let original = try #require(MenuBarIconPresentation.reportedApplicationIcon(app))
    #expect(shown.hasMenuBarIcon == false)
    #expect(!shown.icon.isTemplate)
    #expect(shown.icon.size == original.size)
    #expect(model.residentItems.isEmpty)

    let glyph = NSImage(size: NSSize(width: 22, height: 22))
    model.applyMenuBarIcons([MenuBarIconSnapshot(id: id, pid: app.processIdentifier, image: glyph)])
    #expect(model.item(withID: id)?.icon === glyph)
    #expect(model.items.first?.icon.size == original.size)
    #expect(model.items.first?.hasMenuBarIcon == true)
}

@Test("only sheltered QQ Music replaces live and persisted playback strips with its app icon",
      arguments: ["com.tencent.QQMusicMac", "com.tencent.QQMusicMacHelper", "com.example.player"], [false, true])
@MainActor
func shelteredQQMusicShowsOnlyApplicationIcon(bundleID: String, persisted: Bool) async throws {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    defer { try? FileManager.default.removeItem(at: directory) }
    let id = "ax:\(bundleID):main"
    defaults.set([id], forKey: "shelf.collectedItems")
    _ = NSApplication.shared
    let app = NSRunningApplication.current
    let reference = MenuBarItemReference(
        pid: app.processIdentifier, element: AXUIElementCreateApplication(app.processIdentifier),
        frame: CGRect(x: 900, y: 980, width: 150, height: 22)
    )
    let source = FixtureSource()
    source.entries = [ShelfItem(
        id: id, title: "A song — QQ音乐", icon: NSImage(), application: app,
        menuBarReference: reference
    )]
    let strip = NSImage(size: NSSize(width: 150, height: 22), flipped: false) { _ in
        NSColor.systemGreen.setFill()
        NSBezierPath(ovalIn: NSRect(x: 132, y: 3, width: 16, height: 16)).fill()
        ("A song  ▶  ❚❚" as NSString).draw(at: NSPoint(x: 2, y: 3), withAttributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor
        ])
        return true
    }
    if persisted {
        #expect(MenuBarIconDiskCache(directory: directory).store(strip, for: id))
    }
    let model = ShelfViewModel(
        source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 },
        iconStore: MenuBarIconDiskCache(directory: directory)
    )
    model.hasScreenCapturePermission = true
    await model.reload()
    if !persisted {
        model.applyMenuBarIcons([MenuBarIconSnapshot(id: id, pid: app.processIdentifier, image: strip)])
    }

    let shown = try #require(model.items.first)
    #expect(model.items.count == 1)
    #expect(shown.id == id)
    #expect(shown.menuBarReference === reference)
    #expect(shown.hasMenuBarIcon)
    // Keep the captured artwork and original reference available to the
    // activation/restore path; only the shelf's presentation is replaced.
    #expect(model.item(withID: id)?.icon.size == strip.size)
    if bundleID == "com.tencent.QQMusicMac" {
        let original = try #require(MenuBarIconPresentation.reportedApplicationIcon(app))
        #expect(MenuBarIconPresentation.renderedImage(for: shown.icon).tiffRepresentation
            == MenuBarIconPresentation.renderedImage(for: original).tiffRepresentation)
        #expect(MenuBarIconPresentation.displaySize(for: shown.icon) == NSSize(width: 24, height: 24))
        #expect(MenuBarIconPresentation.shelfWidth(for: shown.icon) == 38)
    } else {
        #expect(shown.icon.size == strip.size)
        #expect(MenuBarIconPresentation.displaySize(for: shown.icon).width > 100)
    }

    reference.frame.origin.y = 5
    model.setCollected(false, id: id)
    model.refresh()
    #expect(model.items.isEmpty)
    #expect(model.residentItems.first?.icon.size == strip.size)
}

@Test("an item with no application identity still uses the question-mark placeholder")
@MainActor
func itemWithoutApplicationUsesQuestionMark() async throws {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["sync"], forKey: "shelf.collectedItems")
    let source = FixtureSource()
    source.entries = [fixture("sync", hidden: true)]
    let model = ShelfViewModel(source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 })
    model.hasScreenCapturePermission = true
    await model.reload()
    let shown = try #require(model.items.first)
    #expect(shown.hasMenuBarIcon == false)
    #expect(shown.icon.isTemplate)
    #expect(shown.icon.size.height == 18)
}

@Test("a captured menu glyph survives a fresh hidden-item scan without a Dock icon replacement")
@MainActor
func capturedGlyphSurvivesRefresh() async {
    let suite = "ShelterBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["sync"], forKey: "shelf.collectedItems")
    let source = FixtureSource()
    source.entries = [fixture("sync", hidden: true)]
    let model = ShelfViewModel(source: source, defaults: defaults, isTrusted: { true }, isVisible: { $0.minY < 30 })
    model.hasScreenCapturePermission = true
    await model.reload()
    let originalGlyph = NSImage(size: NSSize(width: 20, height: 22))
    model.applyMenuBarIcons([MenuBarIconSnapshot(id: "sync", pid: getpid(), image: originalGlyph)])
    source.entries = [fixture("sync", hidden: true)]
    await model.reload()
    #expect(model.items.first?.icon === originalGlyph)
    #expect(model.items.first?.hasMenuBarIcon == true)
    // A failed offscreen recapture returns no images and keeps the last good glyph.
    model.applyMenuBarIcons([])
    #expect(model.items.first?.icon === originalGlyph)
    model.hasScreenCapturePermission = false
    model.refresh()
    #expect(model.items.first?.hasMenuBarIcon == false)
    #expect(model.items.first?.icon !== originalGlyph)
}

@Test("a delayed snapshot from another process cannot replace a current item's glyph")
@MainActor
func wrongProcessGlyphIsRejected() async {
    let source = FixtureSource()
    source.entries = [fixture("sync")]
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    model.hasScreenCapturePermission = true
    await model.reload()
    let unrelatedImage = NSImage(size: NSSize(width: 20, height: 22))
    model.applyMenuBarIcons([MenuBarIconSnapshot(id: "sync", pid: getpid() + 1, image: unrelatedImage)])
    #expect(model.residentItems.first?.hasMenuBarIcon == false)
    #expect(model.residentItems.first?.icon !== unrelatedImage)
}

@Test("watchdog timeouts do not queue stale AX scans behind an unresponsive app")
@MainActor
func repeatedTimeoutsDoNotQueueInventoryScans() async {
    let item = fixture("cached")
    let source = BlockedFixtureSource(entries: [fixture("fresh")])
    defer { source.release() }
    let model = ShelfViewModel(source: source, isTrusted: { true }, isVisible: { _ in true })
    model.remember(item)
    model.refresh()

    await model.reload(budget: .milliseconds(20))
    for _ in 0..<5 { await model.reload(budget: .milliseconds(20)) }
    #expect(model.residentItems.map(\.id) == ["cached"])
    source.release()
    for _ in 0..<100 where source.finished == 0 {
        try? await Task.sleep(for: .milliseconds(5))
    }
    // Give any erroneously queued jobs an opportunity to run after release.
    try? await Task.sleep(for: .milliseconds(100))
    #expect(source.calls == 1)
    #expect(model.residentItems.map(\.id) == ["cached"])

    await model.reload()
    #expect(source.calls == 2)
    #expect(model.residentItems.map(\.id) == ["fresh"])
}

@Test("permission revoked during inventory scanning clears actionable entries")
@MainActor
func permissionRevokedDuringInventoryScanClearsItems() async {
    let source = BlockedFixtureSource(entries: [fixture("fresh")])
    defer { source.release() }
    var trusted = true
    let model = ShelfViewModel(source: source, isTrusted: { trusted }, isVisible: { _ in true })
    model.remember(fixture("cached"))
    model.refresh()
    let reload = Task { @MainActor in await model.reload() }
    for _ in 0..<100 where source.calls == 0 {
        try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(source.calls == 1)
    trusted = false
    source.release()
    await reload.value
    #expect(!model.hasAccessibilityPermission)
    #expect(model.items.isEmpty)
    #expect(model.residentItems.isEmpty)
    #expect(model.allItems.isEmpty)
}
