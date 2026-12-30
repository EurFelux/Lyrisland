import AppKit
@testable import Lyrisland
import Testing

struct IslandHoverBehaviorTests {
    private static let frame = CGRect(x: 100, y: 100, width: 200, height: 60)
    private static let inside = CGPoint(x: 200, y: 110)
    private static let hidden = IslandHoverState(isHidden: true, passesClicksThrough: true)

    private func resolve(
        current: IslandHoverState = .normal,
        behavior: IslandHoverBehavior,
        pointer: CGPoint = inside,
        islandFrame: CGRect = frame,
        optionHeld: Bool = false,
        isMouseDown: Bool = false
    ) -> IslandHoverState {
        .resolve(
            current: current,
            behavior: behavior,
            pointer: pointer,
            panelFrame: Self.frame,
            islandFrame: islandFrame,
            optionHeld: optionHeld,
            isMouseDown: isMouseDown
        )
    }

    @Test("Option gives the opposite of the chosen behavior", arguments: [
        (IslandHoverBehavior.keepVisible, false, IslandHoverState.normal),
        (.keepVisible, true, hidden),
        (.autoHide, false, hidden),
        (.autoHide, true, .normal),
    ])
    func optionInverts(behavior: IslandHoverBehavior, optionHeld: Bool, expected: IslandHoverState) {
        #expect(resolve(behavior: behavior, optionHeld: optionHeld) == expected)
    }

    @Test("The island comes back once the pointer leaves, even mid-drag", arguments: [false, true])
    func pointerOutside(isMouseDown: Bool) {
        let state = resolve(
            current: Self.hidden,
            behavior: .autoHide,
            pointer: CGPoint(x: 50, y: 110),
            isMouseDown: isMouseDown
        )
        #expect(state == .normal)
    }

    @Test("A press keeps the current state", arguments: [IslandHoverState.normal, hidden])
    func pressKeepsState(current: IslandHoverState) {
        #expect(resolve(current: current, behavior: .autoHide, isMouseDown: true) == current)
        #expect(resolve(current: current, behavior: .keepVisible, isMouseDown: true) == current)
    }

    @Test("The transparent margin never hides the island but lets clicks through", arguments: IslandHoverBehavior.allCases)
    func transparentMargin(behavior: IslandHoverBehavior) {
        let clickThrough = IslandHoverState(isHidden: false, passesClicksThrough: true)
        let aboveDetached = resolve(
            behavior: behavior,
            pointer: CGPoint(x: 200, y: Self.frame.maxY - 5),
            islandFrame: IslandHoverState.islandFrame(in: Self.frame, mode: .detached)
        )
        #expect(aboveDetached == clickThrough)
        let besideAttached = resolve(
            behavior: behavior,
            pointer: CGPoint(x: Self.frame.minX + 5, y: 110),
            islandFrame: IslandHoverState.islandFrame(in: Self.frame, mode: .attached)
        )
        #expect(besideAttached == clickThrough)
    }

    @Test("A pointer against the top of the screen is on the attached island")
    func topScreenEdge() {
        let state = resolve(
            behavior: .autoHide,
            pointer: CGPoint(x: 200, y: Self.frame.maxY),
            islandFrame: IslandHoverState.islandFrame(in: Self.frame, mode: .attached)
        )
        #expect(state == Self.hidden)
    }

    @Test("Keeps the island visible unless a known behavior is stored")
    func storedBehavior() throws {
        let suiteName = "IslandHoverBehaviorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(IslandHoverBehavior.stored(in: defaults) == .keepVisible)
        defaults.set("unknown", forKey: IslandHoverBehavior.defaultsKey)
        #expect(IslandHoverBehavior.stored(in: defaults) == .keepVisible)
        defaults.set(IslandHoverBehavior.autoHide.rawValue, forKey: IslandHoverBehavior.defaultsKey)
        #expect(IslandHoverBehavior.stored(in: defaults) == .autoHide)
    }

    @Test("The controller answers the messages a tracking area sends its owner")
    @MainActor
    func trackingAreaSelectors() {
        #expect(IslandHoverController.instancesRespond(to: #selector(NSResponder.mouseEntered(with:))))
        #expect(IslandHoverController.instancesRespond(to: #selector(NSResponder.mouseExited(with:))))
    }
}
