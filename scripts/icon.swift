import AppKit
let output = CommandLine.arguments[1]
let image = NSImage(size:NSSize(width:512,height:512))
image.lockFocus()
NSColor(calibratedRed:0.1,green:0.38,blue:0.3,alpha:1).setFill()
NSBezierPath(roundedRect:NSRect(x:26,y:26,width:460,height:460),xRadius:108,yRadius:108).fill()
NSColor(calibratedWhite:0.97,alpha:1).setStroke()
let shackle = NSBezierPath(); shackle.lineWidth = 25; shackle.lineCapStyle = .round
shackle.move(to:NSPoint(x:179,y:276)); shackle.line(to:NSPoint(x:179,y:327)); shackle.curve(to:NSPoint(x:333,y:327),controlPoint1:NSPoint(x:179,y:426),controlPoint2:NSPoint(x:333,y:426)); shackle.line(to:NSPoint(x:333,y:276)); shackle.stroke()
NSColor(calibratedWhite:0.97,alpha:1).setFill()
NSBezierPath(roundedRect:NSRect(x:139,y:122,width:234,height:181),xRadius:28,yRadius:28).fill()
NSColor(calibratedRed:0.1,green:0.38,blue:0.3,alpha:1).setFill()
NSBezierPath(ovalIn:NSRect(x:238,y:209,width:36,height:36)).fill()
NSBezierPath(roundedRect:NSRect(x:247,y:174,width:18,height:47),xRadius:7,yRadius:7).fill()
image.unlockFocus()
let bitmap = NSBitmapImageRep(data:image.tiffRepresentation!)!
try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:output))
