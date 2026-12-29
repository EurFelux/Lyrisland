import Foundation
@testable import Lyrisland
import Testing

struct PanelPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    private let panel = CGSize(width: 230, height: 370)

    @Test("Panel opens to the right of the window with the tops aligned")
    func opensToTheRight() {
        let window = CGRect(x: 400, y: 300, width: 640, height: 460)
        let origin = PanelPlacement.origin(forPanelSize: panel, anchoredTo: window, within: screen)

        #expect(origin.x == window.maxX + PanelPlacement.gap)
        #expect(origin.y == window.maxY - panel.height)
    }

    @Test("Panel flips to the left when it would overflow the right edge")
    func flipsToTheLeft() {
        let window = CGRect(x: 1100, y: 300, width: 640, height: 460)
        let origin = PanelPlacement.origin(forPanelSize: panel, anchoredTo: window, within: screen)

        #expect(origin.x == window.minX - PanelPlacement.gap - panel.width)
    }

    @Test("Panel stays on screen when neither side has room")
    func clampsWhenNoSideFits() {
        let narrowScreen = CGRect(x: 0, y: 0, width: 800, height: 600)
        let window = CGRect(x: 40, y: 40, width: 700, height: 500)
        let origin = PanelPlacement.origin(forPanelSize: panel, anchoredTo: window, within: narrowScreen)

        #expect(origin.x >= narrowScreen.minX)
        #expect(origin.x + panel.width <= narrowScreen.maxX)
    }

    @Test("Panel is pushed down when the window sits near the top edge")
    func clampsToTopEdge() {
        let window = CGRect(x: 400, y: 900, width: 640, height: 460)
        let origin = PanelPlacement.origin(forPanelSize: panel, anchoredTo: window, within: screen)

        #expect(origin.y + panel.height <= screen.maxY)
        #expect(origin.y >= screen.minY)
    }

    @Test("Origins are expressed in the coordinate space of the given screen")
    func respectsScreenOrigin() {
        // A second display to the left of the main one has a negative origin.
        let secondary = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let window = CGRect(x: -1500, y: 300, width: 640, height: 460)
        let origin = PanelPlacement.origin(forPanelSize: panel, anchoredTo: window, within: secondary)

        #expect(origin.x >= secondary.minX)
        #expect(origin.x + panel.width <= secondary.maxX)
    }

    // MARK: - Avoiding the island

    private let laptop = CGRect(x: 0, y: 57, width: 1512, height: 892)
    private let picker = CGSize(width: 480, height: 528)
    private let pickerMin = CGSize(width: 380, height: 300)

    private func pickerFrame(avoiding island: CGRect, within bounds: CGRect) -> CGRect? {
        PanelPlacement.frame(forWindowSize: picker, minSize: pickerMin, avoiding: island, within: bounds)
    }

    @Test("Window opens centered below the island at full size")
    func opensBelowIsland() throws {
        let island = CGRect(x: 486, y: 610, width: 540, height: 372)
        let frame = try #require(pickerFrame(avoiding: island, within: laptop))

        #expect(frame.size == picker)
        #expect(frame.midX == island.midX)
        #expect(frame.maxY == island.minY - PanelPlacement.gap)
    }

    @Test("Window opens beside the island when there is no room below")
    func opensBesideIsland() throws {
        let island = CGRect(x: 100, y: 300, width: 540, height: 372)
        let frame = try #require(pickerFrame(avoiding: island, within: laptop))

        #expect(frame.size == picker)
        #expect(frame.minX == island.maxX + PanelPlacement.gap)
        #expect(laptop.contains(frame))
    }

    @Test("Window shrinks when no side has room for its full size")
    func shrinksBelowIsland() throws {
        let small = CGRect(x: 0, y: 60, width: 1280, height: 715)
        let island = CGRect(x: 370, y: 428, width: 540, height: 372)
        let frame = try #require(pickerFrame(avoiding: island, within: small))

        #expect(frame.width == picker.width)
        #expect(frame.height == 428 - PanelPlacement.gap - 60)
        #expect(!frame.intersects(island))
    }

    @Test("Window near a screen edge stays on a second display", arguments: [
        CGRect(x: -205, y: 1690, width: 540, height: 372),
        CGRect(x: 1175, y: 1690, width: 540, height: 372),
        CGRect(x: 400, y: 982, width: 540, height: 372),
    ])
    func staysOnSecondDisplay(island: CGRect) throws {
        let display = CGRect(x: -205, y: 982, width: 1920, height: 1080)
        let frame = try #require(pickerFrame(avoiding: island, within: display))

        #expect(display.contains(frame))
        #expect(!frame.intersects(island))
    }

    @Test("There is no frame when even the smallest window fits nowhere")
    func noRoom() {
        let tiny = CGRect(x: 0, y: 0, width: 700, height: 500)
        #expect(pickerFrame(avoiding: CGRect(x: 80, y: 100, width: 540, height: 372), within: tiny) == nil)
    }
}
