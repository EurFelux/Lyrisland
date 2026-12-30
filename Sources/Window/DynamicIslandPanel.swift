import AppKit
import SwiftUI

/// A borderless, always-on-top floating panel that mimics the iOS Dynamic Island.
final class DynamicIslandPanel: NSPanel {
    private(set) var positionMode: IslandPositionMode
    private var hasAppliedScreenLayout = false
    private var hoverController: IslandHoverController?

    init(contentView: some View) {
        positionMode = UserDefaults.standard.islandPositionMode
        // Calculate initial size without screen info — notch detection is deferred
        // until the panel is ordered on screen (see orderFront).
        let initialSize = IslandContentView.size(for: .compact, attached: positionMode == .attached)

        super.init(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        level = .statusBar + 1
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isMovableByWindowBackground = false
        animationBehavior = .utilityWindow

        let hostingView = NSHostingView(rootView: contentView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear

        // macOS 14+: disable the automatic window background that NSHostingView adds
        if #available(macOS 14.0, *) {
            hostingView.sceneBridgingOptions = []
        }

        // Use a plain transparent container to ensure no AppKit background leaks
        let container = NSView(frame: NSRect(origin: .zero, size: initialSize))
        container.wantsLayer = true
        container.layer?.backgroundColor = .clear
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])

        self.contentView = container
        hoverController = IslandHoverController(panel: self)

        applyPosition()
    }

    // MARK: - Position Mode

    /// Switch between attached and detached modes.
    func setPositionMode(_ mode: IslandPositionMode) {
        guard mode != positionMode else { return }
        if positionMode == .detached {
            saveDetachedPosition()
        }

        positionMode = mode
        UserDefaults.standard.islandPositionMode = mode
        applyPosition()

        NotificationCenter.default.post(name: .islandPositionModeChanged, object: mode)
    }

    /// Position the panel according to the current mode.
    private func applyPosition() {
        switch positionMode {
        case .attached:
            positionAttachedToMenuBar()
        case .detached:
            if let saved = UserDefaults.standard.islandDetachedPosition {
                setFrameOrigin(saved)
            } else {
                positionBelowMenuBar()
            }
        }
    }

    /// Center the panel horizontally, flush with the top of the screen (no gap).
    private func positionAttachedToMenuBar() {
        guard let screen = screen ?? NSScreen.main else { return }
        setFrameOrigin(IslandPlacement.attachedOrigin(panelSize: frame.size, screenFrame: screen.frame))
    }

    /// Position below the menu bar (default detached fallback).
    private func positionBelowMenuBar() {
        guard let screen = NSScreen.main else { return }
        setFrameOrigin(
            IslandPlacement.detachedFallbackOrigin(panelSize: frame.size, visibleFrame: screen.visibleFrame)
        )
    }

    private func saveDetachedPosition() {
        UserDefaults.standard.islandDetachedPosition = frame.origin
    }

    /// Whether the current position is close enough to snap back to attached mode.
    private func isNearAttachedPosition() -> Bool {
        guard let screen = screen ?? NSScreen.main else { return false }
        let distanceFromTop = screen.frame.maxY - frame.maxY
        return distanceFromTop < 20
    }

    // MARK: - Resize

    /// Animate the panel to a new size, keeping the anchor point fixed.
    /// Attached mode: center horizontally on screen, pin to screen top.
    /// Detached mode: keep top-left pinned.
    func animateResize(to newSize: NSSize, duration: TimeInterval = 0.35) {
        let currentFrame = frame

        let newX: CGFloat
        let newY: CGFloat

        if positionMode == .attached, let screen = screen ?? NSScreen.main {
            let origin = IslandPlacement.attachedOrigin(panelSize: newSize, screenFrame: screen.frame)
            newX = origin.x
            newY = origin.y
        } else {
            // Detached: keep top-left pinned
            newX = currentFrame.minX
            newY = currentFrame.maxY - newSize.height
        }

        let newFrame = NSRect(origin: NSPoint(x: newX, y: newY), size: newSize)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.animator().setFrame(newFrame, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.hoverController?.update() }
        }
    }

    // MARK: - Mouse Handling

    private var mouseDownOrigin: NSPoint?
    private var windowOriginOnMouseDown: NSPoint?
    private var isDragUnlocked = false
    private var longPressTimer: Timer?
    private var isInSnapZone = false

    /// How long the user must hold before dragging is allowed.
    private static let longPressDuration: TimeInterval = 0.3

    /// Whether the current mouse sequence hit a SwiftUI control (Menu, Button, etc.)
    /// and should be forwarded to the normal responder chain instead of handled as a panel drag/tap.
    private var isForwardingToControl = false

    override func mouseDown(with event: NSEvent) {
        // Check if the click landed on an interactive SwiftUI control (e.g. Menu / Button).
        // If so, let the normal responder chain handle it instead of our custom drag/tap logic.
        let locationInWindow = event.locationInWindow
        if let hitView = contentView?.hitTest(locationInWindow),
           hitView is NSControl || hitView.enclosingMenuItem != nil {
            isForwardingToControl = true
            super.mouseDown(with: event)
            return
        }
        isForwardingToControl = false

        mouseDownOrigin = NSEvent.mouseLocation
        windowOriginOnMouseDown = frame.origin

        if positionMode == .detached {
            // Already free-floating — allow immediate dragging
            isDragUnlocked = true
        } else {
            isDragUnlocked = false

            // Start long-press timer — when it fires, haptic feedback signals drag is ready
            longPressTimer = Timer.scheduledTimer(withTimeInterval: Self.longPressDuration, repeats: false) { [weak self] _ in
                guard let self else { return }
                isDragUnlocked = true
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)

                // Immediately switch to detached visual state
                if positionMode == .attached {
                    positionMode = .detached
                    UserDefaults.standard.islandPositionMode = .detached
                    NotificationCenter.default.post(name: .islandPositionModeChanged, object: IslandPositionMode.detached)
                }
            }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if isForwardingToControl { super.mouseDragged(with: event)
            return
        }
        guard isDragUnlocked, let origin = mouseDownOrigin, let windowOrigin = windowOriginOnMouseDown else { return }

        let current = NSEvent.mouseLocation
        let newX = windowOrigin.x + (current.x - origin.x)
        let newY = windowOrigin.y + (current.y - origin.y)
        setFrameOrigin(NSPoint(x: newX, y: newY))

        // Update snap zone feedback
        let nearSnap = isNearAttachedPosition()
        if nearSnap != isInSnapZone {
            isInSnapZone = nearSnap
            NotificationCenter.default.post(name: .islandSnapZoneChanged, object: nearSnap)
            if nearSnap {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        if isForwardingToControl { isForwardingToControl = false
            super.mouseUp(with: event)
            return
        }

        longPressTimer?.invalidate()
        longPressTimer = nil

        if let origin = mouseDownOrigin {
            let end = NSEvent.mouseLocation
            let distance = hypot(end.x - origin.x, end.y - origin.y)

            if distance < 5 {
                // Click — toggle island state
                NotificationCenter.default.post(name: .islandTapped, object: nil)
            } else if isDragUnlocked {
                // Drag ended — snap back to attached if near top, otherwise save detached position
                if isNearAttachedPosition() {
                    setPositionMode(.attached)
                } else {
                    saveDetachedPosition()
                }
            }
        }
        if isInSnapZone {
            isInSnapZone = false
            NotificationCenter.default.post(name: .islandSnapZoneChanged, object: false)
        }

        mouseDownOrigin = nil
        windowOriginOnMouseDown = nil
        isDragUnlocked = false
    }

    override func orderFront(_ sender: Any?) {
        super.orderFront(sender)
        applyScreenDependentLayoutIfNeeded()
        hoverController?.update()
    }

    override func orderFrontRegardless() {
        super.orderFrontRegardless()
        // `orderFrontRegardless()` does not go through `orderFront(_:)`, and it is
        // how the island is shown at launch — without this the first layout pass
        // never ran and the island stayed sized (and centered) for a screen
        // without a notch.
        applyScreenDependentLayoutIfNeeded()
        hoverController?.update()
    }

    /// Re-applies the layout that needs a real screen, once the panel has one.
    ///
    /// The size the panel was created with is a guess: notch detection needs the
    /// screen the panel ends up on, and the notch-hugging layout is wider than
    /// the plain compact one. The origin has to follow that size, otherwise the
    /// island sits off-center by half the difference.
    private func applyScreenDependentLayoutIfNeeded() {
        guard !hasAppliedScreenLayout else { return }
        // Consumed on the first appearance whatever the mode, so that showing the
        // island again later never resizes it back down to compact.
        hasAppliedScreenLayout = true

        guard positionMode == .attached else { return }
        setContentSize(IslandContentView.size(
            for: .compact,
            attached: true,
            dualLine: UserDefaults.standard.islandUsesDualLineLyrics,
            artwork: UserDefaults.standard.islandShowsArtwork,
            screen: screen
        ))
        positionAttachedToMenuBar()
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}

extension Notification.Name {
    static let islandTapped = Notification.Name("islandTapped")
    static let islandPositionModeChanged = Notification.Name("islandPositionModeChanged")
    static let islandPositionModeSettingsChanged = Notification.Name("islandPositionModeSettingsChanged")
    static let islandSnapZoneChanged = Notification.Name("islandSnapZoneChanged")
    static let lyricsOffsetAdjust = Notification.Name("lyricsOffsetAdjust")
    static let lyricsOffsetReset = Notification.Name("lyricsOffsetReset")
    static let openLyricsPicker = Notification.Name("openLyricsPicker")
}

extension NSScreen {
    /// Whether this screen has a camera notch (e.g. MacBook Pro/Air built-in display).
    var hasNotch: Bool {
        safeAreaInsets.top > 0
    }

    /// Width of the camera notch in points, or nil when there is no notch
    /// or the geometry can't be measured.
    var notchWidth: CGFloat? {
        Self.notchWidth(auxiliaryLeft: auxiliaryTopLeftArea, auxiliaryRight: auxiliaryTopRightArea)
    }

    /// Pure geometry helper: the horizontal gap between the two auxiliary top
    /// areas (the regions of the menu bar to either side of the notch).
    static func notchWidth(auxiliaryLeft: NSRect?, auxiliaryRight: NSRect?) -> CGFloat? {
        guard let left = auxiliaryLeft, let right = auxiliaryRight else { return nil }
        return right.minX - left.maxX
    }
}
