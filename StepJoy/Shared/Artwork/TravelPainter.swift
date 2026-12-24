import CoreGraphics
import CoreText
import Foundation

// 每次绘制独占一个位图上下文。使用左上角为原点的 540 点画布，文字和位图单独翻转。
nonisolated final class TravelPainter {
    let context: CGContext
    let place: TravelPlace
    let light: Daylight
    var seed: UInt64
    let paper = 0xfff7e1
    var night: Bool { light == .night }
    var sunset: Bool { light == .sunset }

    private init(_ context: CGContext, _ art: TravelArtwork) {
        self.context = context
        place = TravelPlace.named(art.place)
        light = art.light
        seed = place.id.utf8.reduce(UInt64(14_695_981_039_346_656_037)) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
    }

    static func bitmap(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func thumbnail(_ image: CGImage) -> CGImage? {
        let height = 480 * image.height / image.width
        guard let small = bitmap(480, height) else { return nil }
        small.interpolationQuality = .high
        small.draw(image, in: CGRect(x: 0, y: 0, width: 480, height: height))
        return small.makeImage()
    }

    static func draw(_ art: TravelArtwork, background: CGImage?) -> CGImage? {
        let (width, height) = art.pixels
        guard let cg = bitmap(width, height) else { return nil }
        cg.translateBy(x: 0, y: CGFloat(height))
        cg.scaleBy(x: 2, y: -2)
        cg.setLineJoin(.round)
        cg.setLineCap(.round)
        let painter = TravelPainter(cg, art)
        switch art.kind {
        case .landscape: painter.landscape()
        case .postcard:
            guard let background else { return nil }
            painter.postcard(art, background)
        case .stamp, .finish: painter.seal(art)
        case .mileage, .honor: painter.medal(art)
        }
        return cg.makeImage()
    }

    func color(_ hex: Int, _ opacity: Double = 1) -> CGColor {
        CGColor(
            red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255, alpha: opacity)
    }

    func random(_ low: Double = 0, _ high: Double = 1) -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return low + (high - low) * Double(seed >> 32) / 4_294_967_296
    }

    func transform(
        _ x: Double, _ y: Double, _ scale: Double = 1, _ angle: Double = 0, _ body: () -> Void
    ) {
        context.saveGState()
        context.translateBy(x: x, y: y)
        context.rotate(by: angle * .pi / 180)
        context.scaleBy(x: scale, y: scale)
        body()
        context.restoreGState()
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ rgb: Int, _ alpha: Double = 1) {
        context.setFillColor(color(rgb, alpha))
        context.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double? = nil) -> CGPath {
        let r = h ?? w
        return CGPath(
            ellipseIn: CGRect(x: x - w, y: y - r, width: 2 * w, height: 2 * r), transform: nil)
    }

    func fill(_ path: CGPath, _ rgb: Int, _ alpha: Double = 1) {
        context.setFillColor(color(rgb, alpha))
        context.addPath(path)
        context.fillPath()
    }

    func stroke(_ path: CGPath, _ rgb: Int, _ width: Double, _ alpha: Double = 1) {
        context.setStrokeColor(color(rgb, alpha))
        context.setLineWidth(width)
        context.addPath(path)
        context.strokePath()
    }

    // 每组坐标依次表示直线终点，或一到两个贝塞尔控制点与终点。
    func curve(_ points: [[Double]]) -> CGPath {
        let path = CGMutablePath()
        for row in points {
            func point(_ i: Int) -> CGPoint { CGPoint(x: row[i], y: row[i + 1]) }
            switch row.count {
            case 2: if path.isEmpty { path.move(to: point(0)) } else { path.addLine(to: point(0)) }
            case 4: path.addQuadCurve(to: point(2), control: point(0))
            case 6: path.addCurve(to: point(4), control1: point(0), control2: point(2))
            default: path.closeSubpath()
            }
        }
        return path
    }
    func line(_ positions: [[Double]], _ rgb: Int, _ width: Double = 1, _ alpha: Double = 1) {
        stroke(curve(positions), rgb, width, alpha)
    }
    func shape(_ positions: [[Double]], _ rgb: Int, _ alpha: Double = 1) {
        fill(curve(positions), rgb, alpha)
    }

    func gradient(_ path: CGPath, _ colors: [Int], _ alpha: Double = 1) {
        let area = path.boundingBoxOfPath
        guard
            let gradient = CGGradient(
                colorsSpace: nil, colors: colors.map { color($0, alpha) } as CFArray, locations: nil)
        else { return }
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(
            gradient, start: area.origin, end: CGPoint(x: area.minX, y: area.maxY), options: [])
        context.restoreGState()
    }

    func glow(_ x: Double, _ y: Double, _ r: Double, _ rgb: Int, _ opacity: Double) {
        let point = CGPoint(x: x, y: y)
        guard
            let gradient = CGGradient(
                colorsSpace: nil, colors: [color(rgb, opacity), color(rgb, 0)] as CFArray, locations: nil)
        else { return }
        context.drawRadialGradient(
            gradient, startCenter: point, startRadius: 0, endCenter: point, endRadius: r, options: [])
    }

    func star(_ x: Double, _ y: Double, _ r: Double, _ rgb: Int) {
        transform(x, y, r / 10) {
            shape([[-8, 0], [-1, -1, 0, -10], [1, -1, 8, 0], [1, 1, 0, 10], [-1, 1, -8, 0]], rgb)
        }
    }

    func bird(_ x: Double, _ y: Double, _ scale: Double, _ rgb: Int, _ angle: Double) {
        transform(x, y, scale, angle) {
            shape(
                [
                    [-12, -4], [-4, -5, -1, -1, 0, 0], [4, -5, 7, -5, 13, -4], [5, -4, 2, 0, 0, 3],
                    [-4, -1, -6, -3, -12, -4],
                ], rgb)
        }
    }

    func label(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ width: Double, _ rgb: Int) {
        let font = CTFontCreateWithName("SongtiSC-Bold" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(rgb),
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: attributes))
        let length = CTLineGetTypographicBounds(line, nil, nil, nil)
        transform(x, y, min(1, width / max(1, length))) {
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -length / 2, y: -size * 0.36)
            CTLineDraw(line, context)
        }
    }
}
