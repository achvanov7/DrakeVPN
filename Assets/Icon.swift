import AppKit

let folder = ".build/Drake.iconset"
try FileManager.default.createDirectory(atPath:folder,withIntermediateDirectories:true)
for width in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let n = width * multiplier
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
        let bg = NSBezierPath(roundedRect:NSRect(x:4,y:4,width:92,height:92),xRadius:22,yRadius:22)
        func color(_ rgb:Int) -> NSColor { NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat(rgb>>8&255)/255,blue:CGFloat(rgb&255)/255,alpha:1) }
        NSGradient(starting:color(0x193947),ending:color(0x07121f))!.draw(in:bg,angle:-70)
        func piece(_ c:Int,_ coords:[CGFloat]) {
            let path = NSBezierPath()
            for i in stride(from:0,to:coords.count,by:2) {
                let pt = NSPoint(x:coords[i],y:100-coords[i+1])
                if i==0 { path.move(to:pt) } else { path.line(to:pt) }
            }
            path.close()
            color(c).setFill()
            path.fill()
        }
        piece(0x33c1ac,[15,41,59,51,75,60,61,75,33,70])
        piece(0x159792,[15,41,54,61,33,70])
        piece(0x5cf2ce,[15,41,55,48,54,61])
        piece(0x1cb5a1,[53,33,71,43,75,60,54,61])
        piece(0x8bffe1,[53,33,63,23,77,27,78,37,71,43])
        piece(0x51debf,[53,33,71,43,54,61])
        piece(0xffba70,[78,34,88,40,71,43,78,37])
        piece(0x102636,[69,30,73,30,72,34,69,33])
        NSGraphicsContext.current = nil
        let label = multiplier == 2 ? "@2x" : ""
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(folder)/icon_\(width)x\(width)\(label).png"))
    }
}
