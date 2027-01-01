import Foundation
import Testing
@testable import WatschelCore

@Suite struct EdgeCaseTests {
    private let screen = CGRect(x: 0, y: 70, width: 1440, height: 800)

    private func edges(_ screens: [CGRect], window: (x: CGFloat, width: CGFloat)? = nil, size: CGFloat = 1) -> [Platform] {
        let windows = window.map { [WindowInfo(id: 1, frame: CGRect(x: $0.x, y: 200, width: $0.width, height: 300))] } ?? []
        return platforms(windows: windows, screens: screens, headroom: 66 * size, minWidth: 90 * size, inset: 24 * size)
    }

    /// Mama is let go at a place, then time passes.
    private func drop(
        x: CGFloat, y: CGFloat, _ platforms: [Platform], size: CGFloat = 1, chicks: Int = 0, stays: Bool = false,
        ticks: Int, each: (World) -> Void = { _ in }
    ) -> World {
        var world = World(seed: 1)
        world.scale = size
        world.setChicks(chicks)
        _ = world.tick(0.033, platforms: platforms)
        world.hold(world.ducks[0].id, x: x, y: y)
        world.drop(world.ducks[0].id)
        if stays { world.setStays(world.ducks[0].id, true) }
        for _ in 0..<ticks {
            _ = world.tick(0.033, platforms: platforms)
            each(world)
        }
        return world
    }

    @Test func walksAwayFromTheVeryEndOfAnEdge() {
        // The window hangs over the left side of the screen, and the size makes the offset round badly.
        let edges = edges([screen], window: (-151, 500), size: 1.37)
        var places = Set<CGFloat>()
        _ = drop(x: edges[1].minX, y: 505, edges, size: 1.37, ticks: 18_000) { places.insert($0.ducks[0].body.x) }
        #expect(places.count > 10)
    }

    @Test func fallsSlowlyAtTheSideOfAScreen() {
        #expect(drop(x: 10, y: 800, edges([screen]), ticks: 1).ducks[0].body.y > 700)
        let second = screen.offsetBy(dx: 1440, dy: 0)
        #expect(drop(x: 1440, y: 800, edges([screen, second]), ticks: 1).ducks[0].body.y > 700)
    }

    @Test func staysOnTheLowerOfTwoScreens() {
        let upper = CGRect(x: -200, y: 900, width: 1900, height: 800)
        #expect(drop(x: 700, y: 40, edges([upper, screen]), ticks: 1).ducks[0].body.y == 70)
        #expect(drop(x: 1430, y: 500, edges([upper, screen]), ticks: 200).ducks[0].body.y == 70)
    }

    @Test func chicksDoNotStackOnAShortWindow() {
        let world = drop(x: 500, y: 505, edges([screen], window: (400, 200)), chicks: 5, stays: true, ticks: 3000)
        let places = world.ducks.map(\.body.x).sorted()
        #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 > 1 })
    }

    @Test func ignoresTinyScreens() {
        let tiny = CGRect(x: 1440, y: 0, width: 40, height: 40)
        #expect(edges([screen, tiny]).count == 1)
    }

    @Test func renaming() {
        let piece = Piece(name: "Selbst gemalt", slot: .head)
        #expect(piece.renamed("  Blauer Hut ").name == "Blauer Hut")
        #expect(piece.renamed("Blauer Hut").id == piece.id)
        #expect(piece.renamed(" ") == piece)
        #expect(piece.renamed(String(repeating: "x", count: 99)).name.count == 30)
    }

    @Test func namesInFilesAreShort() throws {
        let name = "a" + String(repeating: "\u{301}", count: 40_000)
        let json = #"{"id":"a","name":"\#(name)","slot":"head","cells":\#(Piece.builtIn[0].cells)}"#
        #expect(try JSONDecoder().decode(Piece.self, from: Data(json.utf8)).name.unicodeScalars.count <= 30)
    }
}
