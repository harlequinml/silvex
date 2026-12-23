// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// The strip of the mark alone, for the Play page before the first session.
struct SilvexStrip: View {
    var body:some View {
        Canvas { context,size in
            let u = size.width/100
            var strip = Path()
            strip.addLines([(75,28),(38,28),(27,43),(73,57),(62,72),(25,72)].map { CGPoint(x:$0.0*u,y:$0.1*u) })
            context.stroke(strip,with:.color(Color(rgb:0x2A2A29)),style:StrokeStyle(lineWidth:11.5*u,lineJoin:.miter,miterLimit:3))
            var tail = Path()
            tail.addLines([(73,57),(62,72),(25,72)].map { CGPoint(x:$0.0*u,y:$0.1*u) })
            context.stroke(tail,with:.color(Color(rgb:0x2A378C)),style:StrokeStyle(lineWidth:11.5*u,lineJoin:.miter,miterLimit:3))
        }
    }
}

// An angular S folded from one strip of metal.
struct SilvexMark: View {
    var body: some View {
        Canvas { context,size in
            let u = size.width/100
            let points = [(75,28),(38,28),(27,43),(73,57),(62,72),(25,72)].map { CGPoint(x:$0.0*u,y:$0.1*u) }
            let plate = Path(roundedRect:CGRect(origin:.zero,size:size),cornerRadius:23*u,style:.continuous)
            context.fill(plate,with:.linearGradient(Gradient(colors:[Color(rgb:0x3A3A38),Color(rgb:0x111110)]),
                                                    startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
            context.stroke(plate,with:.color(.white.opacity(0.14)),lineWidth:1.2*u)
            var strip = Path()
            strip.addLines(points)
            context.stroke(strip,with:.linearGradient(
                Gradient(stops:[.init(color:.white,location:0),.init(color:Color(rgb:0xC4C2BA),location:0.55),
                                .init(color:Color(rgb:0x4A63F0),location:0.86)]),
                startPoint:CGPoint(x:60*u,y:26*u),endPoint:CGPoint(x:36*u,y:76*u)),
                           style:StrokeStyle(lineWidth:11.5*u,lineCap:.butt,lineJoin:.miter,miterLimit:3))
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}
