import AppKit

/// Fades the island out and lets clicks through to whatever is behind it, as
/// `IslandHoverBehavior` asks, while the pointer is on the panel.
///
/// A panel that ignores mouse events is not told when the pointer leaves, and
/// watching ⌥ in other apps through event monitors needs a permission. So a
/// tracking area only reports the pointer's arrival; from then until it leaves,
/// a timer reads the pointer and the modifier keys. Nothing runs otherwise.
@MainActor
final class IslandHoverController: NSObject {
    private static let pollInterval: TimeInterval = 1.0 / 30
    private static let fadeDuration: TimeInterval = 0.18

    private weak var panel: DynamicIslandPanel?
    private var trackingArea: NSTrackingArea?
    private var timer: Timer?
    private var state = IslandHoverState.normal

    init(panel: DynamicIslandPanel) {
        self.panel = panel
        super.init()
        installTrackingArea()
    }

    /// Matches the panel to the pointer, and keeps doing so until the pointer leaves.
    /// Call it when the panel appears or moves, as that can put it under a resting pointer.
    func update() {
        guard let panel else {
            stopPolling()
            return
        }
        let pointer = NSEvent.mouseLocation
        let isMouseDown = NSEvent.pressedMouseButtons != 0
        apply(.resolve(
            current: state,
            behavior: .stored(),
            pointer: pointer,
            panelFrame: panel.frame,
            islandFrame: IslandHoverState.islandFrame(in: panel.frame, mode: panel.positionMode),
            optionHeld: NSEvent.modifierFlags.contains(.option),
            isMouseDown: isMouseDown
        ))

        // A fast drag can briefly outrun the panel, so a press keeps the timer going.
        if panel.isVisible, isMouseDown || IslandHoverState.contains(panel.frame, pointer) {
            startPolling()
        } else {
            stopPolling()
        }
    }

    /// The selectors are spelled out because AppKit sends exactly these, and outside
    /// an `NSResponder` subclass Swift would derive `mouseEnteredWith:` instead.
    @objc(mouseEntered:) func mouseEntered(with _: NSEvent) {
        update()
    }

    /// Required of a tracking area's owner; the timer notices the pointer leaving.
    @objc(mouseExited:) func mouseExited(with _: NSEvent) {}

    private func startPolling() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // `.common` keeps it running while a menu or a drag tracks the mouse.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopPolling() {
        guard let timer else { return }
        timer.invalidate()
        self.timer = nil
        // The old area may have missed the exit and still count the pointer as
        // inside, in which case it would not report the next arrival.
        installTrackingArea()
    }

    private func installTrackingArea() {
        guard let view = panel?.contentView else { return }
        if let trackingArea {
            view.removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag],
            owner: self
        )
        view.addTrackingArea(area)
        trackingArea = area
    }

    private func apply(_ newState: IslandHoverState) {
        guard newState != state, let panel else { return }
        let visibilityChanged = newState.isHidden != state.isHidden
        state = newState

        panel.ignoresMouseEvents = newState.passesClicksThrough
        guard visibilityChanged else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = newState.isHidden ? 0 : 1
        }
    }
}
