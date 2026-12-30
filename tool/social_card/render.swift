// From repository root on macOS: swift tool/social_card/render.swift
// slider.png is a transparent capture of the real Droplets Flutter slider during a drag.
// Only this finished image ships in the website. No font files are redistributed.
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
let w = 1200, h = 630
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                  space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ rgb: UInt32, _ a: CGFloat = 1) -> CGColor {
    return CGColor(srgbRed: CGFloat((rgb >> 16) & 255)/255, green: CGFloat((rgb >> 8) & 255)/255,
                   blue: CGFloat(rgb & 255)/255, alpha: a)
}
func glow(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ hue: UInt32, _ alpha: CGFloat) {
    c.saveGState(); c.translateBy(x: x, y: y); c.scaleBy(x: width, y: height)
    let g = CGGradient(colorsSpace: cs, colors: [color(hue, alpha), color(hue, 0)] as CFArray, locations: [0,1])!
    c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
    c.restoreGState()
}
func label(_ s: String, _ name: String, _ size: CGFloat, _ track: CGFloat, _ x: CGFloat, _ y: CGFloat, _ rgb: UInt32) {
    let f = CTFontCreateWithName(name as CFString, size, nil)
    let ats: [NSAttributedString.Key: Any] = [
       .init(kCTFontAttributeName as String): f, .init(kCTKernAttributeName as String): track,
       .init(kCTForegroundColorAttributeName as String): color(rgb)]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: ats))
    c.textPosition = CGPoint(x: x, y: y); CTLineDraw(line, c)
}
let b = CGRect(x: 0,y: 0,width: w,height: h)
c.setFillColor(color(0x0b0d13)); c.fill(b)
glow(1100,465,750,585,0x1c5b5a,0.62)
glow(710,25,585,400,0x2d344a,0.51)
glow(60,580,680,500,0x202337,0.45)
// Engraved light contours: the left side stays quiet at phone preview size.
c.saveGState(); c.translateBy(x: 998,y: 346); c.rotate(by: 0.30)
for i in 0..<16 {
    let t = CGFloat(i)
    let dx = 211 + t*22, dy = 99 + t*14
    c.setStrokeColor(color(i%4 == 0 ? 0x9fc6c0 : 0x8faead, 0.15 - t*0.005))
    c.setLineWidth(i%4 == 0 ? 1.25 : 0.8)
    c.strokeEllipse(in: CGRect(x: -dx, y: -dy, width: 2*dx, height: 2*dy))
}
c.restoreGState()
glow(155,310,505,445,0x0c0e15,0.92)
// Product, not a redrawn lookalike: lift the slider and its refractive lens over the stage.
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: "tool/social_card/slider.png") as CFURL, nil)!
let slider = CGImageSourceCreateImageAtIndex(src,0,nil)!
c.saveGState(); c.translateBy(x: 875, y: 316); c.rotate(by: 0.34)
c.interpolationQuality = .high
let width: CGFloat = 663, height = width * CGFloat(slider.height) / CGFloat(slider.width)
c.setShadow(offset: CGSize(width: 0,height: -16),blur: 28,color: color(0x00080d,0.65))
c.draw(slider,in: CGRect(x: -width/2,y:-height/2,width:width,height:height)); c.restoreGState()
// Same lowercase Avenir Next Medium wordmark used in the approved film end card.
let pearlURL = URL(fileURLWithPath: "pkg/droplets_ui/example/ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png")
let pearlSource = CGImageSourceCreateWithURL(pearlURL as CFURL, nil)!
let pearl = CGImageSourceCreateImageAtIndex(pearlSource, 0, nil)!
let mark = CGRect(x: 58, y: 433, width: 42, height: 42)
c.saveGState()
c.clip(to: mark, mask: pearl)
c.setFillColor(color(0x9ef0ce))
c.fill(mark)
c.restoreGState()
label("COMPONENT LIBRARY", "HelveticaNeue-Medium", 15, 2, 112, 448, 0xa8c2bc)
label("droplets ui", "AvenirNext-Medium", 103, -1.2, 59, 316, 0xf6faf8)
label("Liquid glass for Flutter", "HelveticaNeue", 35, -0.45, 65, 249, 0xc5d2d2)
c.setStrokeColor(color(0xb7c7ce,0.16)); c.setLineWidth(1)
c.move(to: CGPoint(x:65,y:103)); c.addLine(to: CGPoint(x:1135,y:103)); c.strokePath()
label("droplets.makerr.site", "HelveticaNeue-Medium", 22, 0, 65, 59, 0xd4dfdc)
let out = URL(fileURLWithPath: "pkg/droplets_ui/example/web/social/droplets-ui-card-v2.jpg")
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.jpeg.identifier as CFString,1,nil)!
CGImageDestinationAddImage(dest,c.makeImage()!,[kCGImageDestinationLossyCompressionQuality: 0.94] as CFDictionary); precondition(CGImageDestinationFinalize(dest))
