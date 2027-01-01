import SwiftUI
import WatschelCore

/// What the tiles of the developer window show.
enum DeveloperPicture: View {
    /// A window with that much snow, 0 to 1.
    case snow(CGFloat)
    case ball, snowman, toss, grip
    case season(Season)
    case cake, bouquet, fireworks
    case duck(Pose)
    case hearts, jump, tipped, asleep, startled
    case bigHeart, confetti, puff, family, update

    static let size = CGSize(width: 100, height: 84)

    var body: some View {
        ZStack(alignment: .bottom) {
            backdrop
            things
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    // MARK: Behind

    @ViewBuilder
    private var backdrop: some View {
        switch self {
        case .snow(let amount): window(amount)
        case .ball, .snowman, .toss, .grip:
            sky(0x8FB0D3, 0xCFDEEC)
            Color.white.frame(height: 14)
        case .season(.winter), .puff: sky(0x8FB0D3, 0xCFDEEC)
        case .season(.spring), .family: sky(0xA9D6E8, 0xDFF0D8)
        case .season(.summer): sky(0x7CC4E8, 0xD3EEFA)
        case .season(.autumn): sky(0xE9CFA6, 0xF6E7CC)
        case .fireworks: sky(0x1C223E, 0x424A70)
        default: Color.clear
        }
    }

    private func sky(_ top: Int, _ bottom: Int) -> some View {
        LinearGradient(colors: [Color(rgb: top), Color(rgb: bottom)], startPoint: .top, endPoint: .bottom)
    }

    private func window(_ amount: CGFloat) -> some View {
        ZStack {
            sky(0x8FB0D3, 0xCFDEEC)
            Canvas { context, size in
                let edge: CGFloat = 58
                for x in stride(from: CGFloat(0), to: size.width, by: 3) where amount > 0 {
                    let waves = (1.5 + amount * 2) * sin(x * 0.1 + 1) + 1.5 * sin(x * 0.23)
                    let height = ((amount * 32 + 2 + waves) / 3).rounded() * 3
                    context.fill(Path(CGRect(x: x, y: edge - height, width: 3, height: height)), with: .color(.white))
                }
                context.fill(
                    Path(CGRect(x: 0, y: edge, width: size.width, height: size.height - edge)),
                    with: .color(Color(rgb: 0xE4E7EA)))
                for (i, color) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
                    let button = CGRect(x: 12 + CGFloat(i) * 12, y: 67, width: 7, height: 7)
                    context.fill(Path(ellipseIn: button), with: .color(Color(rgb: color)))
                }
            }
        }
    }

    // MARK: In front

    @ViewBuilder
    private var things: some View {
        switch self {
        case .snow: EmptyView()
        case .ball: ball(5.5, pixel: 3).offset(y: -11)
        case .grip:
            Circle().fill(Color(rgb: 0x35B86A).opacity(0.35)).frame(width: 48).offset(y: -8)
            Sprite(image: SpriteImages.ringed(BallLook(radius: 4.5)), pixel: 3).offset(y: -16)
        case .snowman:
            // Each one covers the topmost row of the one below.
            ball(5, pixel: 2).offset(y: -12)
            ball(4, pixel: 2, .middle(arms: 4, hasButtons: true)).offset(y: -32)
            ball(3, pixel: 2, .head(eyes: 0, hasNose: true, hat: 0)).offset(y: -48)
        case .toss:
            duck(.stand).offset(x: -12, y: -12)
            ball(2.5, pixel: 2.5).offset(x: 32, y: -48)
        case .season(.winter): middle(Self.flake, 6)
        case .season(.spring): middle(Self.flower, 7)
        case .season(.summer): middle(Self.sun, 6)
        case .season(.autumn): middle(Self.leaf, 6)
        case .cake: middle(SpriteImages.cakes[1], 5)
        case .bouquet: middle(SpriteImages.bouquet, 5)
        case .fireworks: middle(Self.rocket, 6)
        case .duck(let pose): duck(pose).offset(y: -12)
        case .hearts:
            duck(.happy).offset(y: -10)
            Sprite(image: SpriteImages.heart, pixel: 2.5).offset(x: -30, y: -52)
            Sprite(image: SpriteImages.heart, pixel: 1.5).offset(x: -18, y: -68)
        case .jump: duck(.flap).offset(y: -22)
        case .tipped:
            Sprite(image: SpriteImages.tipped(.mama, .happy, .lies, wearing: []), pixel: 3).offset(y: -14)
        case .asleep:
            duck(.sleep).offset(x: -6, y: -12)
            Sprite(image: SpriteImages.snore, pixel: 2.5).offset(x: 34, y: -56)
        case .startled:
            duck(.flap).offset(x: -6, y: -18)
            Sprite(image: SpriteImages.exclamation, pixel: 3).offset(x: 34, y: -50)
        case .bigHeart:
            middle(SpriteImages.heart, 8)
            Sprite(image: SpriteImages.heart, pixel: 3).offset(x: -34, y: -56)
            Sprite(image: SpriteImages.heart, pixel: 3.5).offset(x: 34, y: -60)
        case .confetti:
            Canvas { context, size in
                for i in 0..<42 {
                    let isWide = i % 2 == 0
                    let piece = CGRect(
                        x: CGFloat(i * 29 % Int(size.width)), y: CGFloat(7 + i * 47 % 69), width: isWide ? 4 : 7,
                        height: isWide ? 7 : 4)
                    let color = SpriteImages.confettiColors[i % SpriteImages.confettiColors.count]
                    context.fill(Path(piece), with: .color(Color(rgb: color)))
                }
            }
        case .puff:
            Canvas { context, size in
                for i in 0..<26 {
                    let (angle, radius) = (Double(i) * 2.4, 5 + Double(i) * 1.25)
                    let side: CGFloat = i % 3 == 0 ? 8 : 5
                    let bit = CGRect(
                        x: size.width / 2 - 3 + cos(angle) * radius, y: size.height / 2 - 3 + sin(angle) * radius * 0.8,
                        width: side, height: side)
                    context.fill(Path(bit), with: .color(.white))
                }
            }
        case .family:
            Sprite(image: SpriteImages.duck(.chick, .stand), pixel: 2.5).offset(x: -28, y: -12)
            Sprite(image: SpriteImages.duck(.mama, .stand), pixel: 2.5).offset(x: 12, y: -12)
        case .update: middle(Self.arrow, 6)
        }
    }

    private func duck(_ pose: Pose) -> some View { Sprite(image: SpriteImages.duck(.mama, pose), pixel: 3) }

    private func ball(_ radius: CGFloat, pixel: CGFloat, _ part: BallLook.Part = .plain) -> some View {
        Sprite(image: SpriteImages.ball(BallLook(radius: radius, part: part)), pixel: pixel)
    }

    private func middle(_ image: CGImage, _ pixel: CGFloat) -> some View {
        Sprite(image: image, pixel: pixel).frame(maxHeight: .infinity)
    }

    // MARK: Pixels

    private static func image(_ rows: String, _ colors: [Character: Int]) -> CGImage {
        SpriteImages.image(rows.split(separator: "\n").map(Array.init), colors)
    }

    static let sun = image(
        """
        ....y....
        .y..y..y.
        ..yyyyy..
        ..yyyyy..
        yyyyyyyyy
        ..yyyyy..
        ..yyyyy..
        .y..y..y.
        ....y....
        """, ["y": 0xF4B92E])
    static let moon = image(
        """
        ..yyy..
        .yyy...
        yyy....
        yyy....
        yyy...y
        .yyyyy.
        ..yyy..
        """, ["y": 0xF4CF58])
    private static let flake = image(
        """
        ....w....
        .w..w..w.
        ..w.w.w..
        ...www...
        wwwwwwwww
        ...www...
        ..w.w.w..
        .w..w..w.
        ....w....
        """, ["w": 0xFFFFFF])
    private static let flower = image(
        """
        .pp.pp.
        ppppppp
        pppyppp
        .pyyyp.
        pppyppp
        ppppppp
        .pp.pp.
        """, ["p": 0xF48FB1, "y": 0xF4B92E])
    private static let leaf = image(
        """
        ....l....
        ..l.l.l..
        ..lllll..
        lllldllll
        .llldlll.
        ..lldll..
        .llldlll.
        ....d....
        ....d....
        """, ["l": 0xE0762F, "d": 0x9C4518])
    private static let rocket = image(
        """
        .....y.....
        ..y..r..y..
        ...r...r...
        .....b.....
        .y.r...r.y.
        yr.b...b.ry
        .y.r...r.y.
        .....b.....
        ...r...r...
        ..y..r..y..
        .....y.....
        """, ["y": 0xF4B92E, "r": 0xEC5F78, "b": 0x5AA9E6])
    private static let arrow = image(
        """
        ...gg...
        ...gg...
        ...gg...
        gggggggg
        .gggggg.
        ..gggg..
        ...gg...
        ........
        gggggggg
        gggggggg
        """, ["g": 0x4E9A5B])
}
