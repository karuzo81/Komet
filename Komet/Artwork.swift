import Foundation
import CoreGraphics
import CoreText

enum BlockDesign: String, CaseIterable {
    case classic, neon, crystal, paper
    var title: String {
        switch self {
        case .classic: return "Klassik"
        case .neon: return "Neon"
        case .crystal: return "Kristall"
        case .paper: return "Papier"
        }
    }
}

enum Backdrop: String, CaseIterable {
    case lake, sunset, ocean, black
    var title: String {
        switch self {
        case .lake: return "Bergsee"
        case .sunset: return "Retro"
        case .ocean: return "Tiefsee"
        case .black: return "Schwarz"
        }
    }
}

func ink(_ value: Int, _ alpha: Double = 1) -> CGColor {
    CGColor(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255,
            blue: Double(value & 255) / 255, alpha: alpha)
}

enum Art {
    static func image(_ w: Int, _ h: Int, draw: (CGContext) -> Void) -> CGImage {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: 1, y: -1)
        draw(c)
        return c.makeImage()!
    }

    static func circle(_ c: CGContext, _ p: Point, _ r: Double, _ color: CGColor) {
        c.setFillColor(color)
        c.fillEllipse(in: CGRect(x: p.x-r, y: p.y-r, width: 2*r, height: 2*r))
    }

    static func star(_ c: CGContext, _ x: Double, _ y: Double, _ s: Double, _ color: Int) {
        c.setFillColor(ink(color))
        c.fill(CGRect(x: x-s, y: y-1, width: s*2, height: 2))
        c.fill(CGRect(x: x-1, y: y-s, width: 2, height: s*2))
        c.fill(CGRect(x: x-2, y: y-2, width: 4, height: 4))
    }

    // Render the night landscape once at half resolution for crisp pixel edges.
    static let sky = image(350, 550) { c in
        c.setShouldAntialias(false)
        var seed: UInt64 = 241
        func random(_ limit: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1
            return Int(seed >> 32) % limit
        }
        let colors = [0x0C1126, 0x141E43, 0x353775, 0x925884, 0x271F49].map { ink($0) }
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                  locations: [0, 0.53, 0.74, 0.84, 1])!
        c.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 550), options: [])
        for _ in 0..<240 {
            let size = random(10) == 0 ? 2 : 1
            c.setFillColor(ink(0xB6CEFF, 0.2 + Double(random(60))/100))
            c.fill(CGRect(x: random(350), y: random(440), width: size, height: size))
        }
        for (x,y) in [(25,202), (82,304), (295,120), (220,259), (147,360), (320,305), (118,169)] {
            star(c, Double(x), Double(y), 3, 0x91ADE3)
        }
        let moon = Point(264, 379)
        for r in stride(from: 68, through: 24, by: -8) { circle(c, moon, Double(r), ink(0xFFAFCA, 0.045)) }
        circle(c, moon, 21, ink(0xFFDBBB))
        c.setFillColor(ink(0xF9A499))
        for (y,width) in [(383,39),(387,37),(393,29),(396,23)] {
            c.fill(CGRect(x: 264-width/2, y: y, width: width, height: 2))
        }
        for _ in 0..<30 {
            c.setFillColor(ink(0xF7A6B8, 0.14))
            c.fill(CGRect(x: random(350), y: 395+random(57), width: 10+random(75), height: 1+random(2)))
        }
        func ridge(_ heights: [Int], _ color: Int, _ trees: Bool = false) {
            c.setFillColor(ink(color))
            for x in 0..<350 {
                let v = Double(x) / 350 * Double(heights.count-1)
                let i = Int(v)
                let y = heights[i] + Int(Double(heights[i+1]-heights[i]) * (v-Double(i))) + random(3)
                c.fill(CGRect(x: x, y: y, width: 1, height: 550-y))
                if trees && random(7) == 0 {
                    let h = random(22) + 10 + abs(x-175)/8
                    for j in 0..<h {
                        let w = j/6 - (j%9 == 0 ? 1 : 0)
                        c.fill(CGRect(x: x-w, y: y+j-h+3, width: max(1,2*w+1), height: 1))
                    }
                }
            }
        }
        ridge([396,423,397,430,409,382,407,402,435,418,425,395,406], 0x493568)
        ridge([429,404,445,423,456,434,455,428,413], 0x2F295A)
        ridge([418,464,448,469,482,452,470,445], 0x1B2044)
        c.setFillColor(ink(0x323566))
        c.fill(CGRect(x: 0,y: 471,width: 350,height: 79))
        for _ in 0..<260 {
            let x = random(350)
            c.setFillColor(ink(abs(x-252)<27 ? 0xFEA598 : 0x8592E3, 0.25))
            c.fill(CGRect(x: x, y: 471+random(64), width: 2+random(19), height: 1))
        }
        ridge([451,478,510,530,526,504,469], 0x131936, true)
        ridge([484,516,532,545,531,521,493], 0x090F24, true)
    }

    static func comet(_ c: CGContext) {
        c.setShouldAntialias(false)
        for i in 0..<21 {
            for j in 0..<21 {
                let d = hypot(Double(i-6), Double(j-14))
                let a = abs(i+j-20)
                var color = 0
                if i >= 5 && j < 16 && a <= 6 && i <= 20 - a - (a%3)*2 {
                    color = a < 3 ? 0xFFE285 : 0xFF805A
                }
                if d <= 6.2 { color = 0xFF784D }
                if d <= 4.8 { color = 0xFFCE55 }
                if d <= 3.6 { color = 0xFFFAE3 }
                if color != 0 {
                    c.setFillColor(ink(color))
                    c.fill(CGRect(x: i, y: j, width: 1, height: 1))
                }
            }
        }
    }

    // Keep five-digit scores exact. Longer labels use three significant digits.
    static func counter(_ value: Int) -> String {
        let digits = String(value)
        guard digits.count > 5 else { return digits }
        let unit = (digits.count - 1) / 3
        let whole = digits.count - 3 * unit
        var fraction = String(digits.prefix(3).dropFirst(whole))
        while fraction.last == "0" { fraction.removeLast() }
        let suffix = ["", "k", "M", "G", "T", "P", "E"][unit]
        return String(digits.prefix(whole)) + (fraction.isEmpty ? "" : "," + fraction) + suffix
    }

    static func text(_ c: CGContext, _ value: String, _ p: Point, _ size: Double, _ color: Int) {
        let font = CTFontCreateWithName("AvenirNext-Heavy" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink(color)
        ]))
        c.saveGState()
        c.textMatrix = .identity
        c.translateBy(x: p.x, y: p.y)
        c.scaleBy(x: 1, y: -1)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        if bounds.width > 78 {
            let scale = 78 / bounds.width
            c.scaleBy(x: scale, y: scale)
        }
        c.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, c)
        c.restoreGState()
    }

    // Generate each theme once. A logarithmic component gives early rounds
    // more of the hue wheel, while the linear part keeps late rounds changing.
    private static let classic = spectrum(start: 3.15, base: 120, peak: 248)
    private static let electric = spectrum(start: 2.85, base: 67, peak: 255)
    private static let mineral = spectrum(start: 2.53, base: 104, peak: 241)
    private static let paper = spectrum(start: 2.25, base: 157, peak: 237)

    // Rounding can map several consecutive hues to one RGB value. Search
    // outward one channel step at a time to keep their colors close together.
    private static func uniqueRGB(_ r: Int, _ g: Int, _ b: Int, used: inout Set<Int>) -> Int {
        var radius = 0
        while true {
            let range = -radius...radius
            for red in range where (0...255).contains(r + red) {
                for green in range where (0...255).contains(g + green) {
                    for blue in range where (0...255).contains(b + blue) {
                        guard max(abs(red), abs(green), abs(blue)) == radius else { continue }
                        let rgb = ((r + red) << 16) | ((g + green) << 8) | (b + blue)
                        if used.insert(rgb).inserted { return rgb }
                    }
                }
            }
            radius += 1
        }
    }

    private static func spectrum(start: Double, base: Int, peak: Int) -> [Int] {
        let count = Tile.colorPeriod
        var used = Set<Int>(minimumCapacity: count)
        var result = [0x5FFFC0] // The green pickup is outside the block spectrum.
        used.insert(result[0])
        for i in 0..<count {
            let x = Double(i) / Double(count)
            let progress = 0.48 * x + 0.52 * log1p(1500 * x) / log1p(1500.0)
            let hue = start + 6 * progress
            let wave = 2 * Double.pi * x
            // Lift dark blues to keep the numbers legible in every design.
            let blueLift = Double(max(0, 149 - base)) * max(0, 1 - abs(hue - 4))
            let low = Double(base) + 22 * sin(31 * wave) + blueLift
            let high = Double(peak) - 6 * (1 - cos(19 * wave))
            func channel(_ offset: Double) -> Int {
                let t = (hue + offset).truncatingRemainder(dividingBy: 6)
                let strength = max(0, min(1, abs(t - 3) - 1))
                return Int((low + strength * (high - low)).rounded())
            }
            result.append(uniqueRGB(channel(0), channel(4), channel(2), used: &used))
        }
        result.append(result[1])
        return result
    }

    static func palette(_ shade: Double, design: BlockDesign = .classic) -> (Int, Int, Int) {
        if shade == 0 { return (0x5FFFC0,0x1F9981,0x0A3B39) }
        let colors: [Int]
        switch design {
        case .classic: colors = classic
        case .neon: colors = electric
        case .crystal: colors = mineral
        case .paper: colors = paper
        }
        let index = Int(shade)
        let weight = shade - Double(index)
        let a = colors[index], b = colors[index+1]
        func channel(_ shift: Int) -> Int {
            let low = (a >> shift) & 255
            let high = (b >> shift) & 255
            return low + Int((Double(high - low) * weight).rounded())
        }
        let r = channel(16), g = channel(8), bValue = channel(0)
        func tint(_ amount: Double) -> Int {
            let red = Int(Double(r) * amount)
            let green = Int(Double(g) * amount)
            let blue = Int(Double(bValue) * amount)
            return (red << 16) | (green << 8) | blue
        }
        return (tint(1), tint(design == .paper ? 0.71 : 0.56), tint(0.15))
    }

    static func tile(_ c: CGContext, _ t: Tile, design: BlockDesign = .classic) {
        let p = t.center
        let (face, edge, label) = palette(t.shade, design: design)
        if t.hp == 0 {
            circle(c,p,39,ink(face,0.12))
            circle(c,p,30,ink(face))
            circle(c,p,25,ink(0x10333E))
            c.setFillColor(ink(face))
            c.fill(CGRect(x:p.x-15,y:p.y-4,width:30,height:8))
            c.fill(CGRect(x:p.x-4,y:p.y-15,width:8,height:30))
            return
        }
        // Every material fills the exact square used by Game.nextHit.
        let h = Tile.halfSide
        let box = CGRect(x: -h, y: -h, width: 2*h, height: 2*h)
        c.saveGState()
        c.translateBy(x: p.x, y: p.y)
        c.clip(to: box)
        func fill(_ rect: CGRect, _ color: Int, _ alpha: Double = 1) {
            c.setFillColor(ink(color, alpha))
            c.fill(rect)
        }
        switch design {
        case .classic:
            fill(box, face)
            fill(CGRect(x:-h, y:h-8, width:2*h, height:8), edge)
            fill(CGRect(x:-h, y:-h, width:2*h, height:4), 0xFFFFFF, 0.43)
        case .neon:
            fill(box, face)
            fill(box.insetBy(dx:4, dy:4), label)
            for (inset, alpha) in [(4.0,0.22), (7.0,0.10)] {
                c.setStrokeColor(ink(face, alpha))
                c.setLineWidth(3)
                c.stroke(box.insetBy(dx:inset+1.5, dy:inset+1.5))
            }
        case .crystal:
            fill(box, face)
            let outer = [CGPoint(x:-h,y:-h), CGPoint(x:h,y:-h), CGPoint(x:h,y:h), CGPoint(x:-h,y:h)]
            let inner = outer.map { CGPoint(x:$0.x * 0.82, y:$0.y * 0.74) }
            let light = [0.55,-0.48,-0.94,0.27]
            for i in outer.indices {
                let j = (i+1) % outer.count
                polygon(c, [outer[i], outer[j], inner[j], inner[i]],
                        ink(light[i] > 0 ? 0xFFFFFF : edge, abs(light[i])))
            }
        case .paper:
            fill(box, face)
            for y in stride(from: -h+8, to: h, by: 9) {
                fill(CGRect(x:-h, y:y, width:2*h, height:1.2), edge, 0.32)
            }
            fill(CGRect(x:-h+9, y:-h, width:1.6, height:2*h), edge, 0.5)
        }
        c.restoreGState()
        text(c, counter(t.hp), p + Point(0, design == .classic ? -3 : 0), 45, design == .neon ? face : label)
    }

    static func board(_ c: CGContext, game g: Game, aim: Point?,
                      blocks: BlockDesign = .classic, backdrop: Backdrop = .lake) {
        background(c, backdrop)
        c.saveGState()
        let top = Double(Round.spawnRow) * 100
        c.clip(to: CGRect(x: 0, y: top, width: Game.width, height: Game.height - top))
        c.translateBy(x:0, y:-100*g.drop*g.drop)
        for t in g.round.tiles { tile(c,t,design: blocks) }
        c.restoreGState()
        if let aim {
            let end = g.guideEnd(aim)
            let line = end - g.origin
            let direction = line.unit
            for d in stride(from: 24.0, to: line.length - 5, by: 23) {
                circle(c, g.origin + direction*d, 4.2, ink(0xFFFFFF,0.85))
            }
            circle(c, end, 8, ink(0xFFF9E5))
        }
        for spark in g.sparks {
            let r = 6 * spark.life / 0.36
            c.setFillColor(ink(palette(spark.shade, design: blocks).0))
            c.fill(CGRect(x:spark.position.x-r,y:spark.position.y-r,width:2*r,height:2*r))
        }
        if let p = g.bonusText, g.bonusTime > 0 {
            text(c, "+1", p + Point(0, -75*(0.65-g.bonusTime)), 38, 0x5FFFC0)
        }
        c.setFillColor(ink(0x9CC4FF, 0.55))
        c.fill(CGRect(x:0,y:Game.height-3,width:Game.width,height:3))
        if g.phase != .firing || g.waiting > 0 {
            circle(c,g.origin,25,ink(0xFFBA59,0.17))
            circle(c,g.origin,16,ink(0xFFAD43))
            circle(c,g.origin,11,ink(0xFFFAEC))
        }
        if let x = g.firstReturn { circle(c, Point(x,Game.floor),11,ink(0xFFCA69)) }
        for b in g.balls {
            for i in 1...4 {
                circle(c,b.position - b.direction * Double(i*8),Double(11-i*2),ink(0xFFCA68,0.62-Double(i)*0.13))
            }
            circle(c,b.position,11,ink(0xFFFBED))
        }
    }
}

// MARK: - Static scenery

extension Art {
    private static func polygon(_ c: CGContext, _ points: [CGPoint], _ color: CGColor) {
        c.setFillColor(color)
        c.addLines(between: points)
        c.closePath()
        c.fillPath()
    }

    static func background(_ c: CGContext, _ choice: Backdrop) {
        let scene: CGImage
        switch choice {
        case .lake: scene = sky
        case .sunset: scene = sunset
        case .ocean: scene = ocean
        case .black:
            c.setFillColor(ink(0))
            c.fill(CGRect(x:0, y:0, width:Game.width, height:Game.height))
            return
        }
        c.saveGState()
        c.interpolationQuality = choice == .lake ? .none : .high
        c.translateBy(x: 0, y: Game.height)
        c.scaleBy(x: 1, y: -1)
        let h = Game.width * Double(scene.height) / Double(scene.width)
        c.draw(scene, in: CGRect(x:0, y:0, width:Game.width, height:h))
        c.restoreGState()
    }

    private static func gradient(_ c: CGContext, _ colors: [Int], _ start: CGPoint, _ end: CGPoint) {
        let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: colors.map { ink($0) } as CFArray, locations: nil)!
        c.drawLinearGradient(ramp, start:start, end:end, options:[.drawsAfterEndLocation])
    }

    // One cached raster per landscape keeps the cost of a frame independent of the scene detail.
    private static let sunset = image(700,900) { c in
        gradient(c, [0x100C25, 0x221039, 0x3E1053, 0xA72A61], .zero, CGPoint(x:0,y:680))
        for i in 1...96 {
            let p = Point(Double(i*367 % 700), Double(i*i*173 % 548))
            circle(c,p,i % 11 == 0 ? 2 : 1,ink(0xE2B9FF,0.42))
        }
        for r in stride(from: 232, through: 112, by: -8) {
            circle(c, Point(350,604), Double(r), ink(0xFF5979,0.027))
        }
        c.saveGState()
        c.addEllipse(in: CGRect(x:234,y:488,width:232,height:232))
        c.clip()
        c.addRect(CGRect(x:230,y:480,width:240,height:74))
        for i in 0..<8 {
            c.addRect(CGRect(x:230,y:556+i*16,width:240,height:13-i))
        }
        c.clip()
        gradient(c,[0xFFCC6E,0xF77962,0xE1358B],CGPoint(x:0,y:488),CGPoint(x:0,y:688))
        c.restoreGState()
        for layer in 0...1 {
            var x = 0
            while x < 700 {
                let w = 17 + (x*29+layer*11) % 31
                let h = 12 + (x*37 + layer*67 + 55) % (45 + abs(350-x)/3)
                let y = 680 - h + layer*32
                c.setFillColor(ink(layer == 0 ? 0x471342 : 0x1C0E32))
                c.fill(CGRect(x:x, y:y, width:w+1, height:h))
                if h > 95 { c.fill(CGRect(x:x+w/2,y:y-30,width:2,height:32)) }
                c.setFillColor(ink(layer == 0 ? 0xFF79B9 : 0xB18BFF,0.47))
                for u in stride(from:x+4,to:x+w-3,by:7) {
                    for v in stride(from:y+6,to:680,by:11) where (u*13+v*5)%9 < 2 {
                        c.fill(CGRect(x:u,y:v,width:3,height:4))
                    }
                }
                x += w
            }
        }
        gradient(c,[0x390F47,0x0C091D],CGPoint(x:0,y:680),CGPoint(x:0,y:900))
        c.setStrokeColor(ink(0xB66AFF,0.54))
        c.setLineWidth(1.7)
        for i in -12...12 {
            c.move(to: CGPoint(x:350+i*30,y:680))
            c.addLine(to: CGPoint(x:350+i*190,y:900))
        }
        for y in [680,686,695,708,727,756,801,872] {
            c.move(to:CGPoint(x:0,y:y))
            c.addLine(to:CGPoint(x:700,y:y))
        }
        c.strokePath()
        c.setFillColor(ink(0xFF76BA,0.8))
        c.fill(CGRect(x:0,y:679,width:700,height:3))
    }

    private static let ocean = image(700,900) { c in
        gradient(c,[0x116375,0x063C53,0x05273E,0x08142C], .zero, CGPoint(x:0,y:900))
        for i in 0..<26 {
            let x = Double((i*73)%810)
            let w = Double(4+(i*29)%40)
            let h = Double(300+(i*151)%470)
            polygon(c, [CGPoint(x:x,y:0),CGPoint(x:x+w,y:0),CGPoint(x:x-0.42*h+2*w,y:h),
                        CGPoint(x:x-0.42*h-w,y:h)], ink(0x61E5D9,0.027))
        }
        for i in 1...180 {
            let p = Point(Double((i*163)%700),Double((i*i*31+17*i)%842))
            circle(c,p,Double(i%3+1)*0.63,ink(0x8EFFEF,0.16 + Double(i%5)*0.061))
        }
        for (x,y,s) in [(132.0,557.0,1.0),(253,665,0.46),(534,408,0.57)] {
            c.saveGState()
            c.translateBy(x:x,y:y)
            c.scaleBy(x:s,y:s)
            c.rotate(by: x < 300 ? -0.22 : 0.26)
            for radius in stride(from:110,through:46,by:-6) {
                circle(c,Point(0,0),Double(radius),ink(0x29ECD9,0.016))
            }
            c.setLineCap(.round)
            for i in -3...3 {
                let dx = Double(i)*12
                c.setStrokeColor(ink(0x7FFFEF,0.27))
                c.setLineWidth(i%2 == 0 ? 3 : 1.8)
                c.move(to:CGPoint(x:dx,y:10))
                c.addCurve(to:CGPoint(x:dx*0.9-10,y:Double(148-abs(i)*18)),
                           control1:CGPoint(x:dx-28,y:52),control2:CGPoint(x:dx+31,y:88))
                c.strokePath()
            }
            c.move(to:CGPoint(x:-55,y:12))
            c.addCurve(to:CGPoint(x:55,y:12),control1:CGPoint(x:-54,y:-68),control2:CGPoint(x:54,y:-68))
            c.addQuadCurve(to:CGPoint(x:-55,y:12),control:CGPoint(x:0,y:39))
            c.closePath()
            c.setFillColor(ink(0x4EDDCF,0.35))
            c.setStrokeColor(ink(0x85FFF2,0.53))
            c.setLineWidth(2.4)
            c.drawPath(using:.fillStroke)
            c.strokeEllipse(in:CGRect(x:-54,y:0,width:108,height:24))
            c.move(to:CGPoint(x:-34,y:-13))
            c.addQuadCurve(to:CGPoint(x:-9,y:-35),control:CGPoint(x:-27,y:-28))
            c.setLineWidth(5)
            c.strokePath()
            c.restoreGState()
        }
        for i in 0..<22 {
            let x = Double(356 + (i*119)%363)
            let y = Double(598 + (i*47)%92) - (x-356)*0.24
            let r = Double(5 + (i*3)%8)
            c.setFillColor(ink(0x04192B,0.77))
            c.fillEllipse(in:CGRect(x:x-r,y:y-0.42*r,width:r*2,height:r*0.84))
            polygon(c,[CGPoint(x:x+r*0.6,y:y),CGPoint(x:x+r*1.6,y:y-r*0.58),
                       CGPoint(x:x+r*1.6,y:y+r*0.58)],ink(0x04192B,0.77))
        }
        for i in 0..<75 {
            let x = Double((i*97)%730)-15
            let height = (44+abs(350-x)*0.56) * Double(20+(i*41)%80)/100
            c.move(to:CGPoint(x:x-12,y:905))
            c.addCurve(to:CGPoint(x:x+15,y:900-height),control1:CGPoint(x:x-38,y:862),
                       control2:CGPoint(x:x+34,y:940-height))
            c.addQuadCurve(to:CGPoint(x:x+12,y:905),control:CGPoint(x:x+52,y:900-height*0.58))
            c.setFillColor(ink(i%2 == 0 ? 0x064254 : 0x031426,0.8))
            c.fillPath()
        }
    }
}
