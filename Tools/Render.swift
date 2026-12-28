import Foundation
import CoreGraphics
import ImageIO

@main
struct Render {
    static func write(_ image: CGImage, to file: String) {
        let url = URL(fileURLWithPath: file)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        precondition(CGImageDestinationFinalize(dest))
    }

    static func main() {
        let icon = Art.image(1024, 1024) { c in
            c.setFillColor(ink(0x151E46))
            c.fill(CGRect(x:0,y:0,width:1024,height:1024))
            c.scaleBy(x:32,y:32)
            c.translateBy(x:5.5,y:5.5)
            Art.comet(c)
            c.scaleBy(x:0.25,y:0.25)
            Art.star(c, 9, 20, 7, 0x7EE5FB)
            Art.star(c, 69, 64, 5, 0xBCB1FD)
        }
        let rgb = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,
                            space:CGColorSpaceCreateDeviceRGB(), bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        rgb.draw(icon,in:CGRect(x:0,y:0,width:1024,height:1024))
        write(rgb.makeImage()!,to:"Komet/Assets.xcassets/AppIcon.appiconset/Komet.png")
        let game = Game()
        write(Art.image(Int(Game.width), Int(Game.height)) {
            Art.board($0, game: game, aim: game.openingHint)
        }, to: "/tmp/komet-board.png")
    }
}
