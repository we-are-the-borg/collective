import AppKit
import CollectiveKit
import SubspaceKit
import SwiftUI

/// Shows the popover in a borderless panel under the status item and closes it
/// the way a menu bar popover closes: on a click anywhere else, Esc, a Space
/// change or the panel losing key. `MenuBarExtra` did this before the app had its own status item.
///
/// Pinned (the pin button or a drag of the title bar), the panel is a window of
/// its own: it stays open, moves with the title bar, shows on every Space and
/// keeps its place across launches (`PinnedPopoverDefaults`). Becoming key then
/// counts as an opening for the model and resigning key as a closing, so what
/// it showed is read once the user leaves it.
///
/// The SwiftUI content exists only while the panel shows, so its clock neither
/// ticks nor renders in the background; the expansion state lives in the model
/// and survives.
final class PopoverController: NSObject, NSWindowDelegate {
    private let model: CollectiveModel
    private let panel = PopoverPanel()
    private let window = PopoverWindowState()
    /// Set while the panel shows, so a second close is a no-op.
    private var content: NSView?
    private var clickMonitor: Any?
    private var spaceObserver: (any NSObjectProtocol)?
    /// The status item's button, for unpinning back under it.
    private weak var button: NSStatusBarButton?

    /// "Set Up…" in the warning block; whoever opens the window closes the popover.
    var onSetUp: () -> Void = {}
    /// The gear in the footer; whoever opens the window closes the popover.
    var onSettings: () -> Void = {}
    /// The footer's update link; whoever opens the source's settings pane or the update window closes the popover.
    var onOpenUpdate: (UpdateFooterLink.Target) -> Void = { _ in }
    /// Called after every open, close, pin and unpin, for the status item's highlight.
    var onOpenChange: (Bool) -> Void = { _ in }

    var isOpen: Bool { content != nil }
    var isPinned: Bool { window.isPinned }

    init(model: CollectiveModel) {
        self.model = model
        super.init()
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.closeUnlessPinned() }
        panel.onCloseRequest = { [weak self] in self?.close() }
        followSystemAppearance()
        // Selector-based, so the center drops it when the controller goes away.
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(appDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification, object: nil
        )
        // The Appearance pane writes the scheme choice to the defaults (`ThemeDefaults`).
        NotificationCenter.default.addObserver(
            self, selector: #selector(defaultsChanged),
            name: UserDefaults.didChangeNotification, object: nil
        )
        DockPresence.raisePinnedPopover = { [weak self] in self?.bringToFront() }
    }

    /// The content's preferred color scheme reaches a window only from its content view, and
    /// the hosting view sits in `container`; so the panel takes the active scheme's variant
    /// itself, for the menus, dialogs and scroll bars the system draws in it.
    /// Read on every open and whenever the choice, macOS or the catalog changes, as a
    /// pinned popover stays open while Settings › Appearance is in use.
    private func applyAppearance() {
        let appearance = ThemeDefaults.activeNSAppearance()
        if panel.appearance?.name != appearance?.name { panel.appearance = appearance }
    }

    /// Any default the app writes, the pinned popover's position included; only a change of
    /// the active variant reaches the panel.
    @objc private nonisolated func defaultsChanged() {
        Task { @MainActor [weak self] in self?.applyAppearance() }
    }

    /// macOS can turn light or dark while the popover shows, e.g. on the automatic schedule, and
    /// a custom theme's file can change or vanish.
    private func followSystemAppearance() {
        withObservationTracking {
            _ = SystemAppearance.shared.value
            _ = ThemeCatalogStore.shared.catalog
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.applyAppearance()
                self?.followSystemAppearance()
            }
        }
    }

    func open(under button: NSStatusBarButton) {
        guard !isOpen, let buttonWindow = button.window, let screen = buttonWindow.screen else { return }
        self.button = button
        // Before the hosting view builds the first model: the idle classification is fixed at this moment, or at the backlog's end when the popover opens during loading (`CollectiveModel.popoverOpened`, `IdleOpening`).
        model.popoverOpened()
        let hostingView = showContent(on: screen)
        let iconFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let frame = PopoverPlacement.frame(iconFrame: iconFrame, contentSize: hostingView.fittingSize, visibleFrame: screen.visibleFrame)
        panel.setFrame(frame, display: false)
        // Key without activating the app: the frontmost app stays frontmost,
        // while ⌘Z, ⌘⌫, ⌘, and the arrow keys reach the popover.
        panel.makeKeyAndOrderFront(nil)
        panel.showShadow()
        watchForClosing(iconFrame: iconFrame)
        onOpenChange(true)
    }

    /// At launch, when the popover was pinned at quit: pinned again where it
    /// was, without taking key from the frontmost app.
    func restorePinned(button: NSStatusBarButton) {
        guard !isOpen, let topLeft = PinnedPopoverDefaults.topLeft, let main = NSScreen.screens.first else { return }
        self.button = button
        setPinned(true)
        let hostingView = showContent(on: main)
        let frame = PinnedPopoverPlacement.frame(
            topLeft: topLeft, contentSize: hostingView.fittingSize,
            visibleFrames: NSScreen.screens.map(\.visibleFrame), mainVisibleFrame: main.visibleFrame
        )
        panel.setFrame(frame, display: false)
        panel.orderFrontRegardless()
        panel.showShadow()
        updateVisibleHeight()
        PinnedPopoverDefaults.topLeft = Self.topLeft(of: frame)
        onOpenChange(true)
    }

    /// Builds the content into the panel and lays it out once for `screen`.
    private func showContent(on screen: NSScreen) -> NSView {
        applyAppearance()
        window.visibleHeight = screen.visibleFrame.height
        let hostingView = NSHostingView(rootView: PopoverContent(
            model: model,
            window: window,
            onSetUp: { [weak self] in self?.onSetUp() },
            onSettings: { [weak self] in self?.onSettings() },
            onOpenUpdate: { [weak self] in self?.onOpenUpdate($0) },
            onTogglePin: { [weak self] in self?.togglePin() },
            onDragBegan: { [weak self] in self?.pin() },
            onDragEnded: { [weak self] in self?.settlePinned() }
        )
        .themedFromDefaults())
        // The default sizing options let the content size the panel: AppKit
        // then keeps the top edge in place when cards fold or rows appear.
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        let container = panel.container
        container.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        content = hostingView
        model.checkIntegrationsIfStale()
        // The first layout pass measures the list, which starts out empty.
        container.layoutSubtreeIfNeeded()
        return hostingView
    }

    /// Clicks in other apps, on the desktop or on another status item. The
    /// mouse-down on this app's own icon reaches the monitor as well, as if
    /// it went to another app; it is left to the toggle, which would
    /// otherwise reopen what the monitor just closed. A global event has no
    /// window, so its location is on the screen.
    private func watchForClosing(iconFrame: CGRect) {
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            guard !iconFrame.contains(event.locationInWindow) else { return }
            MainActor.assumeIsolated { self?.close() }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func stopWatchingForClosing() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
    }

    // MARK: Pinning

    func togglePin() {
        if isPinned { unpin() } else { pin() }
    }

    /// Where it is; from now on it stays open and moves with the title bar.
    private func pin() {
        guard isOpen, !isPinned else { return }
        stopWatchingForClosing()
        setPinned(true)
        PinnedPopoverDefaults.topLeft = Self.topLeft(of: panel.frame)
        onOpenChange(true)
    }

    /// Back under the icon of the screen it is on, open as a popover again
    /// until the next click elsewhere.
    private func unpin() {
        guard isOpen, isPinned else { return }
        setPinned(false)
        PinnedPopoverDefaults.topLeft = nil
        if let button, let buttonWindow = button.window, let iconScreen = buttonWindow.screen {
            let screen = panel.screen ?? iconScreen
            let iconFrame = PinnedPopoverPlacement.iconFrame(
                buttonWindow.convertToScreen(button.convert(button.bounds, to: nil)),
                from: iconScreen.frame, to: screen.frame
            )
            let size = content?.fittingSize ?? panel.frame.size
            panel.setFrame(PopoverPlacement.frame(iconFrame: iconFrame, contentSize: size, visibleFrame: screen.visibleFrame), display: true)
            watchForClosing(iconFrame: iconFrame)
        } else {
            watchForClosing(iconFrame: .zero)
        }
        panel.makeKeyAndOrderFront(nil)
        onOpenChange(true)
    }

    /// The one place the pinned state changes. Pinned, the popover is a window
    /// of the app's own: the app shows in the Dock and in ⌘Tab (`DockPresence`).
    private func setPinned(_ pinned: Bool) {
        window.isPinned = pinned
        panel.isPinned = pinned
        if pinned { DockPresence.opened(DockPresence.pinnedPopoverID) } else { DockPresence.closed(DockPresence.pinnedPopoverID) }
    }

    /// The app came to the front by ⌘Tab: a pinned popover that is the app's
    /// only window comes along and takes key. With settings or setup open,
    /// that window keeps key (`bringToFront(id:)` activates the app as well).
    /// On the next turn, so an activation that hands on to a terminal at once
    /// leaves it alone.
    @objc private nonisolated func appDidBecomeActive() {
        Task { @MainActor [weak self] in
            guard let self, isOpen, isPinned, NSApp.isActive, DockPresence.showsOnlyPinnedPopover else { return }
            bringToFront()
        }
    }

    /// A click on the icon or a notification while pinned, ⌘Tab or the Dock icon.
    func bringToFront() {
        guard isPinned else { return }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    /// After a move, a change of size or of the screens: kept inside a screen
    /// (`PinnedPopoverPlacement`) and remembered.
    private func settlePinned() {
        guard isPinned, let main = NSScreen.screens.first else { return }
        let frame = PinnedPopoverPlacement.frame(
            topLeft: Self.topLeft(of: panel.frame), contentSize: content?.fittingSize ?? panel.frame.size,
            visibleFrames: NSScreen.screens.map(\.visibleFrame), mainVisibleFrame: main.visibleFrame
        )
        if frame != panel.frame { panel.setFrame(frame, display: true) }
        updateVisibleHeight()
        PinnedPopoverDefaults.topLeft = Self.topLeft(of: frame)
    }

    private func updateVisibleHeight() {
        if let screen = panel.screen, window.visibleHeight != screen.visibleFrame.height {
            window.visibleHeight = screen.visibleFrame.height
        }
    }

    private static func topLeft(of frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX, y: frame.maxY)
    }

    @objc private nonisolated func screenParametersChanged() {
        Task { @MainActor [weak self] in self?.settlePinned() }
    }

    // MARK: Closing

    /// Opening a window from the popover, a jump to a terminal, the icon's
    /// menu: a popover under the icon closes, a pinned one stays.
    func closeUnlessPinned() {
        if !isPinned { close() }
    }

    /// Every path that hides the panel ends here; closing commits the archives
    /// that could still be undone. A pinned popover closes with ⌘W and is no
    /// longer pinned at the next launch.
    func close() {
        // Cleared first: ordering out resigns key, which calls back in here.
        guard let content else { return }
        self.content = nil
        stopWatchingForClosing()
        if isPinned {
            setPinned(false)
            PinnedPopoverDefaults.topLeft = nil
        }
        panel.hideShadow()
        panel.orderOut(nil)
        content.removeFromSuperview()
        model.popoverClosed()
        onOpenChange(false)
    }

    // MARK: NSWindowDelegate

    /// Covers clicks into this app's other windows and the app being switched
    /// away from. A pinned popover stays, and the model takes leaving it as a closing.
    func windowDidResignKey(_ notification: Notification) {
        guard isOpen else { return }
        if isPinned { model.popoverClosed() } else { close() }
    }

    /// A pinned popover counts becoming key as an opening; under the icon it is key from its opening on.
    func windowDidBecomeKey(_ notification: Notification) {
        guard isOpen, isPinned else { return }
        model.pinnedPopoverFocused()
    }

    /// The shadow is a window of its own, which resizing the panel leaves
    /// behind; AppKit keeps the top edge, so the frame moves as well. Pinned,
    /// grown content may reach past the screen's bottom and moves up.
    func windowDidResize(_ notification: Notification) {
        panel.updateShadowFrame()
        settlePinned()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        updateVisibleHeight()
    }
}

/// Where a pinned popover's top-left corner is kept between launches; absent
/// while it is not pinned.
enum PinnedPopoverDefaults {
    static let topLeftKey = "popoverPinnedTopLeft"

    static var topLeft: CGPoint? {
        get {
            guard let stored = UserDefaults.standard.string(forKey: topLeftKey) else { return nil }
            return NSPointFromString(stored)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(NSStringFromPoint(newValue), forKey: topLeftKey)
            } else {
                UserDefaults.standard.removeObject(forKey: topLeftKey)
            }
        }
    }
}

/// The popover's window. Non-activating, so opening it leaves the frontmost
/// app active, yet it can become key for the popover's shortcuts and focus.
///
/// Pinned, it lies at the normal level, so other windows can cover it, and
/// shows on every Space; the title bar moves it (`TitleBarDragArea`).
///
/// Level `.statusBar` puts it with the menu bar it hangs from: above normal
/// and floating windows and the Dock, below menus and tooltips, including the
/// popover's own. The collection behavior shows it on the active Space, also
/// over a full-screen app, and keeps it out of Mission Control and window
/// cycling; a Space change closes it anyway.
///
/// The popover draws its own surface and border; the panel adds
/// Unimatrix's popover shadow, `0 10 30` black 30 %, which the window
/// server's shadow cannot be set to.
final class PopoverPanel: NSPanel {
    /// Hosts the SwiftUI content.
    let container = NSView()
    private let shadow = PopoverShadowWindow()
    var onCancel: () -> Void = {}
    /// ⌘W while pinned; the panel has no menu bar that would send it.
    var onCloseRequest: () -> Void = {}

    var isPinned = false {
        didSet {
            level = isPinned ? .normal : .statusBar
            collectionBehavior = isPinned ? Self.pinnedBehavior : Self.behavior
            shadow.level = level
            shadow.collectionBehavior = collectionBehavior
        }
    }

    static let behavior: NSWindow.CollectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    static let pinnedBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = Self.behavior
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        // The controller closes on resigning key; hiding on its own would skip that.
        hidesOnDeactivate = false
        // The app stays inactive while the popover shows; AppKit suppresses tool tips then.
        allowsToolTipsWhenApplicationIsInactive = true
        contentView = container
    }

    override var canBecomeKey: Bool { true }

    /// Esc.
    override func cancelOperation(_ sender: Any?) {
        onCancel()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isPinned, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
            onCloseRequest()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Puts the shadow under the panel; as a child window it follows the panel's
    /// moves and Spaces and stays right below it.
    func showShadow() {
        updateShadowFrame()
        addChildWindow(shadow, ordered: .below)
    }

    func hideShadow() {
        removeChildWindow(shadow)
        shadow.orderOut(nil)
    }

    func updateShadowFrame() {
        shadow.setFrame(frame.insetBy(dx: -PopoverShadowWindow.margin, dy: -PopoverShadowWindow.margin), display: true)
    }
}

/// Only the popover's shadow, in a window that lets every click through, so a
/// click beside the popover still reaches the app below and closes it.
final class PopoverShadowWindow: NSWindow {
    /// Room around the panel for the blur and the offset: 30 blur reaches 30
    /// beyond the outline, 10 more below.
    static let margin: CGFloat = 40

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .statusBar
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        contentView = PopoverShadowView()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Draws the shadow of a rectangle `margin` inside its bounds. CSS's blur 30
/// is a Gaussian of deviation 15, which is Core Animation's shadow radius 15.
///
/// The shadow sits on a sublayer: AppKit owns the view's backing layer and
/// resets its shadow from `NSView.shadow` when the view moves into a window,
/// which left the opacity at 0.
private final class PopoverShadowView: NSView {
    private let shadowLayer = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shadowLayer.shadowColor = NSColor.black.cgColor
        shadowLayer.shadowOpacity = 0.3
        shadowLayer.shadowRadius = 15
        // The layer's y axis points up: the shadow falls 10 below.
        shadowLayer.shadowOffset = CGSize(width: 0, height: -10)
        layer?.addSublayer(shadowLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Unlike the backing layer, a sublayer animates implicitly; the shadow
        // would trail behind the panel when its cards fold.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowLayer.frame = bounds
        shadowLayer.shadowPath = CGPath(rect: bounds.insetBy(dx: PopoverShadowWindow.margin, dy: PopoverShadowWindow.margin), transform: nil)
        CATransaction.commit()
    }
}
