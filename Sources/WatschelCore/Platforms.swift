#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Foundation

/// One on-screen window. Coordinates are Cocoa style: origin bottom left, y grows upwards.
public struct WindowInfo: Equatable, Sendable {
    public let id: Int
    public let frame: CGRect

    public init(id: Int, frame: CGRect) {
        self.id = id
        self.frame = frame
    }
}

/// A horizontal line a duck can stand on.
public struct Platform: Equatable, Sendable {
    /// Window id, or a negative id for the floor of a screen, see `floor`.
    public let id: Int
    public let minX: CGFloat
    public let maxX: CGFloat
    public let y: CGFloat
    /// Left edge of the whole window. Ducks remember their offset to it, so they ride along.
    public let originX: CGFloat

    public init(id: Int, minX: CGFloat, maxX: CGFloat, y: CGFloat, originX: CGFloat) {
        self.id = id
        self.minX = minX
        self.maxX = maxX
        self.y = y
        self.originX = originX
    }

    /// - Parameters:
    ///   - screen: its number.
    ///   - part: 0 is the Dock or everything, 1 and 2 are left and right of the Dock.
    public static func floor(_ screen: Int, part: Int = 0) -> Int { -1 - screen - 1000 * part }

    public var width: CGFloat { maxX - minX }

    /// A little tolerant, because an offset added to the origin again can be rounded to just beside the edge.
    public func contains(_ x: CGFloat) -> Bool { x >= minX - 0.001 && x <= maxX + 0.001 }
}

/// The part of a screen ducks stand on, and the Dock if it is at the bottom.
public struct ScreenInfo: Equatable, Sendable {
    /// Without menu bar and Dock.
    public let area: CGRect
    /// Where the Dock is, as far as it is known. Its top is the bottom of the area.
    public let dock: CGRect?

    public init(area: CGRect, dock: CGRect? = nil) {
        self.area = area
        self.dock = dock
    }

    /// On the Dock, and beside it at the very bottom, because nobody can stand in the air.
    fileprivate func floors(inset: CGFloat) -> [(part: Int, minX: CGFloat, maxX: CGFloat, y: CGFloat)] {
        guard let dock else { return [(0, area.minX, area.maxX, area.minY)] }
        // Too small to stand on.
        guard dock.width > 3 * inset else { return [(0, area.minX, area.maxX, dock.minY)] }
        return [
            (0, dock.minX, dock.maxX, area.minY), (1, area.minX, dock.minX, dock.minY),
            (2, dock.maxX, area.maxX, dock.minY),
        ].filter { $0.2 - $0.1 > 3 * inset }
    }
}

/// How wide the Dock is at least, because macOS does not tell without permission.
/// - Parameters:
///   - tiles: how many it shows.
///   - height: from the bottom of the screen to where windows begin.
public func dockWidth(tiles: Int, height: CGFloat) -> CGFloat { CGFloat(tiles) * max(height * 0.93 - 14.5, 0) + 24 }

/// Builds the lines ducks can stand on.
/// - Parameters:
///   - windows: ordered front to back.
///   - headroom: a duck needs this much space above an edge (rules out maximised windows).
///   - minWidth: shorter pieces are ignored.
///   - inset: keeps ducks from hanging over the ends.
public func platforms(
    windows: [WindowInfo], screens: [ScreenInfo], headroom: CGFloat, minWidth: CGFloat, inset: CGFloat = 0
) -> [Platform] {
    var result: [Platform] = []
    for (index, info) in screens.enumerated() where info.area.width > 2 * inset {
        let screen = info.area
        for floor in info.floors(inset: inset) {
            result.append(
                Platform(id: Platform.floor(index, part: floor.part), minX: floor.minX + inset, maxX: floor.maxX - inset, y: floor.y,
                    originX: screen.minX))
        }

        for (depth, window) in windows.enumerated() {
            let y = window.frame.maxY
            guard y > screen.minY, y + headroom <= screen.maxY else { continue }

            var pieces = [(max(window.frame.minX, screen.minX), min(window.frame.maxX, screen.maxX))]
            for front in windows[..<depth] where front.frame.minY < y + headroom && front.frame.maxY > y {
                pieces = pieces.flatMap { piece in
                    [(piece.0, min(piece.1, front.frame.minX)), (max(piece.0, front.frame.maxX), piece.1)]
                        .filter { $0.1 - $0.0 >= minWidth }
                }
            }
            for piece in pieces where piece.1 - piece.0 >= minWidth {
                result.append(
                    Platform(id: window.id, minX: piece.0 + inset, maxX: piece.1 - inset, y: y,
                        originX: window.frame.minX))
            }
        }
    }
    return result
}
