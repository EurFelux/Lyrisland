import AppKit

/// What the island does while the pointer rests on it. Holding ⌥ gives the opposite.
enum IslandHoverBehavior: String, CaseIterable, Identifiable {
    /// The island stays interactive; ⌥ hides it.
    case keepVisible
    /// The island gets out of the way; ⌥ keeps it visible and interactive.
    case autoHide

    /// The `UserDefaults` key that stores the chosen behavior's raw value.
    static let defaultsKey = "islandHoverBehavior"

    var id: String {
        rawValue
    }

    static func stored(in defaults: UserDefaults = .standard) -> IslandHoverBehavior {
        defaults.string(forKey: defaultsKey).flatMap(IslandHoverBehavior.init(rawValue:)) ?? .keepVisible
    }

    /// Whether the island is hidden while the pointer is on it.
    func hidesIsland(optionHeld: Bool) -> Bool {
        (self == .autoHide) != optionHeld
    }
}

/// How the panel presents itself for a given pointer position.
struct IslandHoverState: Equatable {
    var isHidden: Bool
    var passesClicksThrough: Bool

    static let normal = IslandHoverState(isHidden: false, passesClicksThrough: false)

    /// - Parameters:
    ///   - panelFrame: the panel's frame, in the same coordinates as `pointer`.
    ///   - islandFrame: the part of the panel the island fills; the rest is transparent.
    ///   - isMouseDown: a press keeps the current state, so that neither a drag of the
    ///     island nor one in the app behind it changes hands halfway.
    static func resolve(
        current: IslandHoverState,
        behavior: IslandHoverBehavior,
        pointer: CGPoint,
        panelFrame: CGRect,
        islandFrame: CGRect,
        optionHeld: Bool,
        isMouseDown: Bool
    ) -> IslandHoverState {
        guard contains(panelFrame, pointer) else { return .normal }
        if isMouseDown { return current }

        // Once a window has set `ignoresMouseEvents`, its transparent pixels stop
        // letting clicks through on their own.
        guard contains(islandFrame, pointer) else {
            return IslandHoverState(isHidden: false, passesClicksThrough: true)
        }
        let hides = behavior.hidesIsland(optionHeld: optionHeld)
        return IslandHoverState(isHidden: hides, passesClicksThrough: hides)
    }

    /// Like `CGRect.contains`, but the top edge counts as inside: a pointer pushed
    /// against the top of the screen sits exactly on an attached island's `maxY`.
    static func contains(_ rect: CGRect, _ point: CGPoint) -> Bool {
        NSMouseInRect(point, rect, false)
    }

    /// The part of the panel the island fills, without the ears' side strips
    /// (attached) or the transition overflow margin above it (detached).
    static func islandFrame(in panelFrame: CGRect, mode: IslandPositionMode) -> CGRect {
        switch mode {
        case .attached:
            return panelFrame.insetBy(dx: IslandContentView.earRadius, dy: 0)
        case .detached:
            var frame = panelFrame
            frame.size.height -= IslandContentView.transitionOverflowMargin
            return frame
        }
    }
}
