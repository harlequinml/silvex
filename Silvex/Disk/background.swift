// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the disk window's background: swift background.swift <folder>, then join both sizes with
// tiffutil -cathidpicheck bg1.png bg2.png -out bg.tiff && tiffutil -lzw bg.tiff -out background.tiff
// White, because Finder draws labels black over a background picture.
import AppKit
let size = NSSize(width:660,height:420)
let ink = NSColor(srgbRed:0.1,green:0.1,blue:0.1,alpha:1)
func text(_ s: String, _ font: NSFont, _ y: CGFloat) {
    let a = NSAttributedString(string:s,attributes:[.font:font,.foregroundColor:ink])
    a.draw(at:NSPoint(x:(size.width-a.size().width)/2,y:y))
}
for scale in [1,2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:660*scale,pixelsHigh:420*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    rep.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
    NSColor.white.setFill()
    NSRect(origin:.zero,size:size).fill()
    text("Drag Silvex into Applications",.systemFont(ofSize:24,weight:.bold),346)
    let arrow = NSBezierPath()
    arrow.move(to:NSPoint(x:288,y:225)); arrow.line(to:NSPoint(x:370,y:225))
    arrow.move(to:NSPoint(x:348,y:247)); arrow.line(to:NSPoint(x:370,y:225)); arrow.line(to:NSPoint(x:348,y:203))
    arrow.lineWidth = 7; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor(srgbRed:0.29,green:0.39,blue:0.94,alpha:1).setStroke(); arrow.stroke()
    text("Then open Silvex from Applications. If macOS blocks it the first time, go to",.systemFont(ofSize:13,weight:.medium),72)
    text("System Settings, Privacy & Security, and choose Open Anyway.",.systemFont(ofSize:13,weight:.medium),52)
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]+"/bg\(scale).png"))
}
