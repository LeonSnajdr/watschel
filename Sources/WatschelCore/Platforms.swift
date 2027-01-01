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
    /// Window id, or a negative id for the floor of a screen.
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

    public var width: CGFloat { maxX - minX }

    /// A little tolerant, because an offset added to the origin again can be rounded to just beside the edge.
    public func contains(_ x: CGFloat) -> Bool { x >= minX - 0.001 && x <= maxX + 0.001 }
}

/// Builds the lines ducks can stand on.
/// - Parameters:
///   - windows: ordered front to back.
///   - screens: visible frames, so the floor is the top of the Dock.
///   - headroom: a duck needs this much space above an edge (rules out maximised windows).
///   - minWidth: shorter pieces are ignored.
///   - inset: keeps ducks from hanging over the ends.
public func platforms(
    windows: [WindowInfo], screens: [CGRect], headroom: CGFloat, minWidth: CGFloat, inset: CGFloat = 0
) -> [Platform] {
    var result: [Platform] = []
    for (index, screen) in screens.enumerated() where screen.width > 2 * inset {
        result.append(
            Platform(id: -1 - index, minX: screen.minX + inset, maxX: screen.maxX - inset, y: screen.minY,
                originX: screen.minX))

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
