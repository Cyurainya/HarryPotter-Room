import SwiftUI
import AppKit

struct CursorArea: NSViewRepresentable {
    let enabled: Bool
    func makeNSView(context: Context) -> WandCursorView { WandCursorView() }
    func updateNSView(_ view: WandCursorView, context: Context) { view.enabled = enabled; view.window?.invalidateCursorRects(for: view) }
}
final class WandCursorView: NSView {
    var enabled = true
    static let wand: NSCursor = {
        let image = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { _ in
            let shadow = NSShadow(); shadow.shadowOffset = NSSize(width: 1, height: -1); shadow.shadowBlurRadius = 2; shadow.shadowColor = .black.withAlphaComponent(0.6); shadow.set()
            let line = NSBezierPath(); line.move(to: NSPoint(x: 5,y: 27)); line.line(to: NSPoint(x: 26,y: 4)); line.lineWidth = 4; line.lineCapStyle = .round
            NSColor(calibratedRed: 0.25, green: 0.13, blue: 0.07, alpha: 1).setStroke(); line.stroke()
            line.lineWidth = 2; NSColor(calibratedRed: 0.67, green: 0.45, blue: 0.23, alpha: 1).setStroke(); line.stroke()
            NSColor(calibratedRed: 1, green: 0.87, blue: 0.55, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 3.5,y: 25.5,width: 3,height: 3)).fill()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: 5,y: 5))
    }()
    override func resetCursorRects() { super.resetCursorRects(); addCursorRect(bounds, cursor: enabled ? Self.wand : .arrow) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
