import Foundation

/// Works out where a window should open relative to another one on screen: a shared
/// panel beside the window that asked for it, or a window clear of the island.
///
/// The shared panel needs this because `NSColorPanel` is a process-wide singleton
/// that restores the position it was last left at, so it happily opens on a
/// different display than the settings window that triggered it.
enum PanelPlacement {
    /// Gap between the two windows.
    static let gap: CGFloat = 12

    /// The origin (bottom-left, in Cocoa screen coordinates) for a panel of `size`
    /// opened from `anchor`: beside the anchor — to its right where there is room,
    /// otherwise to its left — with the top edges aligned, always kept fully
    /// inside `bounds`.
    static func origin(forPanelSize size: CGSize, anchoredTo anchor: CGRect, within bounds: CGRect) -> CGPoint {
        var x = anchor.maxX + gap
        if x + size.width > bounds.maxX {
            let mirrored = anchor.minX - gap - size.width
            x = mirrored >= bounds.minX ? mirrored : bounds.maxX - size.width
        }

        let y = anchor.maxY - size.height
        return CGPoint(
            x: clamp(x, length: size.width, within: bounds.minX ... bounds.maxX),
            y: clamp(y, length: size.height, within: bounds.minY ... bounds.maxY)
        )
    }

    /// The frame for a window of `size` that must not be covered by `obstacle`, a window that always stays on
    /// top: below the obstacle, else to its right, to its left or above it, always inside `bounds`. If the window
    /// fits on no side at its full size, it shrinks, but not below `minSize`.
    ///
    /// Returns `nil` if even `minSize` fits nowhere.
    static func frame(forWindowSize size: CGSize, minSize: CGSize, avoiding obstacle: CGRect, within bounds: CGRect) -> CGRect? {
        func region(minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) -> CGRect {
            CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
        }
        let below = region(minX: bounds.minX, maxX: bounds.maxX, minY: bounds.minY, maxY: min(bounds.maxY, obstacle.minY - gap))
        let right = region(minX: max(bounds.minX, obstacle.maxX + gap), maxX: bounds.maxX, minY: bounds.minY, maxY: bounds.maxY)
        let left = region(minX: bounds.minX, maxX: min(bounds.maxX, obstacle.minX - gap), minY: bounds.minY, maxY: bounds.maxY)
        let above = region(minX: bounds.minX, maxX: bounds.maxX, minY: max(bounds.minY, obstacle.maxY + gap), maxY: bounds.maxY)

        // The preferred origin on each side touches the obstacle; clamping then keeps the window inside the region.
        let centeredX = { (width: CGFloat) in obstacle.midX - width / 2 }
        let topAlignedY = { (height: CGFloat) in obstacle.maxY - height }
        let sides: [(region: CGRect, origin: (CGSize) -> CGPoint)] = [
            (below, { CGPoint(x: centeredX($0.width), y: below.maxY - $0.height) }),
            (right, { CGPoint(x: right.minX, y: topAlignedY($0.height)) }),
            (left, { CGPoint(x: left.maxX - $0.width, y: topAlignedY($0.height)) }),
            (above, { CGPoint(x: centeredX($0.width), y: above.minY) }),
        ]

        func firstSide(fitting needed: CGSize) -> (region: CGRect, origin: (CGSize) -> CGPoint)? {
            sides.first { $0.region.width >= needed.width && $0.region.height >= needed.height }
        }
        guard let side = firstSide(fitting: size) ?? firstSide(fitting: minSize) else { return nil }

        let fitted = CGSize(width: min(size.width, side.region.width), height: min(size.height, side.region.height))
        let origin = side.origin(fitted)
        return CGRect(
            x: clamp(origin.x, length: fitted.width, within: side.region.minX ... side.region.maxX),
            y: clamp(origin.y, length: fitted.height, within: side.region.minY ... side.region.maxY),
            width: fitted.width,
            height: fitted.height
        )
    }

    /// Keeps `origin ..< origin + length` inside `limits`, preferring the lower
    /// edge when the panel is larger than the space available.
    private static func clamp(_ origin: CGFloat, length: CGFloat, within limits: ClosedRange<CGFloat>) -> CGFloat {
        min(max(origin, limits.lowerBound), max(limits.lowerBound, limits.upperBound - length))
    }
}
