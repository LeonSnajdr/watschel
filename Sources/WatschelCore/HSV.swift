/// A colour the way people look for it: hue, saturation and brightness, each from 0 to 1.
public struct HSV: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var value: Double

    public init(hue: Double, saturation: Double, value: Double) {
        self.hue = hue
        self.saturation = saturation
        self.value = value
    }

    public init(rgb: Int) {
        let (r, g, b) = (Double(rgb >> 16 & 0xFF) / 255, Double(rgb >> 8 & 0xFF) / 255, Double(rgb & 0xFF) / 255)
        let high = max(r, g, b)
        let range = high - min(r, g, b)
        var hue = 0.0
        if range > 0 {
            switch high {
            case r: hue = (g - b) / range
            case g: hue = (b - r) / range + 2
            default: hue = (r - g) / range + 4
            }
        }
        self.init(hue: (hue < 0 ? hue + 6 : hue) / 6, saturation: high > 0 ? range / high : 0, value: high)
    }

    public var rgb: Int {
        func channel(_ offset: Double) -> Int {
            let k = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            return Int(((value - value * saturation * max(0, min(k, 4 - k, 1))) * 255).rounded())
        }
        return channel(5) << 16 | channel(3) << 8 | channel(1)
    }
}
