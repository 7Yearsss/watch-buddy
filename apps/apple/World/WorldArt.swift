import CoreGraphics
import Foundation
import ImageIO

/// The small world's pictures (docs/design/14): Ninja Adventure tiles (CC0, World/Art, `world-*.png`) and the
/// pet sheets in Shared/Sprites. Each sheet is loaded once; tiles and frames are cut out of it and kept.
@MainActor
enum WorldArt {
    private static var sheets: [String: CGImage] = [:]
    private struct Cut: Hashable { let name: String, x: Int, y: Int, w: Int, h: Int }
    private static var cuts: [Cut: CGImage] = [:]
    private static var feet: [String: Int] = [:]

    static func sheet(_ name: String) -> CGImage? {
        if let s = sheets[name] { return s }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        sheets[name] = image
        return image
    }

    /// A rectangle of a sheet, in pixels.
    static func cut(_ name: String, _ r: CGRect) -> CGImage? {
        let key = Cut(name: name, x: Int(r.minX), y: Int(r.minY), w: Int(r.width), h: Int(r.height))
        if let c = cuts[key] { return c }
        guard let s = sheet(name), let c = s.cropping(to: r) else { return nil }
        cuts[key] = c
        return c
    }

    /// `tw`×`th` tiles of 16 px, starting at tile (tx, ty).
    static func tile(_ name: String, _ tx: Int, _ ty: Int, _ tw: Int = 1, _ th: Int = 1) -> CGImage? {
        cut(name, CGRect(x: tx * 16, y: ty * 16, width: tw * 16, height: th * 16))
    }

    /// Frame `i` of a strip of `fw`-wide frames (wraps round).
    static func frame(_ name: String, _ i: Int, width fw: Int, height: Int? = nil) -> CGImage? {
        guard let s = sheet(name) else { return nil }
        let n = max(1, s.width / fw), f = ((i % n) + n) % n
        return cut(name, CGRect(x: f * fw, y: 0, width: fw, height: height ?? s.height))
    }

    /// A sheet's frame size in pixels: its height (the pet's and the creatures' frames are square). 48 for the drawn
    /// pets and wild ones; 128 for the adult forms from the creature packs (docs/design/35).
    static func cell(_ name: String) -> Int { sheet(name)?.height ?? 48 }

    /// World pixels per sheet pixel: the 128 px adult forms are drawn at two sheet pixels to a world pixel (64 world
    /// pixels a frame), so their detail shows on the phone's denser bitmap instead of being thrown away.
    static func scale(_ name: String) -> Double { cell(name) > 48 ? 0.5 : 1 }

    static func frames(_ name: String, width fw: Int = 48) -> Int {
        guard let s = sheet(name) else { return 1 }
        return max(1, s.width / fw)
    }

    private static var tops: [String: Int] = [:]

    /// The highest opaque row of a sheet's first frame, in world pixels.
    static func topY(_ name: String) -> Int {
        if let v = tops[name] { return v }
        _ = footY(name)
        return tops[name] ?? 20
    }

    /// The row just under the lowest opaque pixel of a sheet's first frame, in world pixels, so shadows touch the feet.
    static func footY(_ name: String) -> Int {
        if let f = feet[name] { return f }
        var result = 44
        let k = scale(name)
        if let img = frame(name, 0, width: cell(name)) {
            let w = img.width, h = img.height
            var data = [UInt8](repeating: 0, count: w * h * 4)
            let found: Int? = data.withUnsafeMutableBytes { buf -> Int? in
                guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                let p = buf.bindMemory(to: UInt8.self)
                // The buffer's first row is the image's top row.
                top: for y in 0..<h {
                    for x in 0..<w where p[(y * w + x) * 4 + 3] > 0 { tops[name] = Int((Double(y) * k).rounded(.down)); break top }
                }
                for y in stride(from: h - 1, through: 0, by: -1) {
                    for x in 0..<w where p[(y * w + x) * 4 + 3] > 0 { return Int((Double(y + 1) * k).rounded(.up)) }
                }
                return nil
            }
            result = found ?? Int(Double(h) * k)
        }
        feet[name] = result
        return result
    }
}

/// A small bitmap drawn in world pixels with y pointing down, like the prototype's canvas: no smoothing, no
/// anti-aliasing. Shown 2 points per pixel. With a `density` of 2 it holds two bitmap pixels per world pixel, so
/// things can stand at half a world pixel: what moves glides a point at a time instead of jumping two.
struct PixelCanvas {
    let ctx: CGContext
    let width: Int, height: Int
    let density: Double

    init?(width: Int, height: Int, density: Double = 1) {
        guard let ctx = CGContext(data: nil, width: Int(Double(width) * density), height: Int(Double(height) * density), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  // BGRA, the order the display's compositor takes as it is: with RGBA every frame handed
                                  // to a layer is first converted byte by byte on the CPU
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(Double(height) * density))
        ctx.scaleBy(x: 1, y: -1)
        ctx.scaleBy(x: CGFloat(density), y: CGFloat(density))
        ctx.interpolationQuality = .none
        ctx.setShouldAntialias(false)
        self.ctx = ctx
        self.width = width
        self.height = height
        self.density = density
    }

    /// A position on the bitmap's grid (whole world pixels at density 1, halves at 2).
    private func q(_ v: Double) -> CGFloat { CGFloat((v * density).rounded() / density) }

    func image() -> CGImage? { ctx.makeImage() }

    func clear() {
        ctx.saveGState()
        ctx.setBlendMode(.copy)
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()
    }

    func setAlpha(_ a: Double) { ctx.setAlpha(CGFloat(a)) }

    /// An image with its top-left corner at (x, y), upright, optionally mirrored; `scale` world pixels to each of its
    /// pixels (½ for the 128 px adult forms, `WorldArt.scale`).
    func draw(_ img: CGImage?, _ x: Double, _ y: Double, flip: Bool = false, scale: Double = 1) {
        guard let img else { return }
        let w = CGFloat(Double(img.width) * scale), h = CGFloat(Double(img.height) * scale)
        ctx.saveGState()
        ctx.translateBy(x: q(x), y: q(y) + h)
        ctx.scaleBy(x: flip ? -1 : 1, y: -1)
        ctx.draw(img, in: CGRect(x: flip ? -w : 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    /// An image stretched into a `width`×`height` box.
    func draw(_ img: CGImage?, _ x: Double, _ y: Double, width: Double, height: Double) {
        guard let img else { return }
        ctx.saveGState()
        ctx.translateBy(x: q(x), y: q(y) + height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()
    }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: q(x), y: q(y), width: q(w), height: q(h)))
    }

    /// A pixel ellipse, row by row (the prototype's `oval`).
    func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ color: CGColor) {
        guard ry > 0 else { return }
        ctx.setFillColor(color)
        var dy = -ry
        while dy <= ry {
            let w = (rx * (1 - dy * dy / (ry * ry)).squareRoot()).rounded(.down)
            ctx.fill(CGRect(x: q(cx - w), y: q(cy + dy), width: w * 2 + 1, height: 1))
            dy += 1
        }
    }

    /// Runs `body` scaled by (sx, sy) about the point (ox, oy).
    func scaled(about ox: Double, _ oy: Double, _ sx: Double, _ sy: Double, _ body: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: ox, y: oy)
        ctx.scaleBy(x: sx, y: sy)
        ctx.translateBy(x: -ox, y: -oy)
        body()
        ctx.restoreGState()
    }
}

extension CGColor {
    /// "#rrggbb", with an optional alpha.
    /// Made once per colour and alpha: the world asks for the same few dozen every frame.
    static func hex(_ s: String, _ a: CGFloat = 1) -> CGColor {
        let q = (a * 64).rounded() / 64  // alphas that change every frame share a few dozen colours
        let key = HexKey(s: s, a: q)
        if let c = HexKey.made[key] { return c }
        let c = make(s, q)
        if HexKey.made.count > 512 { HexKey.made.removeAll() }
        HexKey.made[key] = c
        return c
    }

    private static func make(_ s: String, _ a: CGFloat) -> CGColor {
        let v = UInt32(s.dropFirst(), radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: a)
    }
}

private struct HexKey: Hashable {
    let s: String, a: CGFloat
    /// Only the world uses it, and the world draws on the main thread.
    nonisolated(unsafe) static var made: [HexKey: CGColor] = [:]
}
