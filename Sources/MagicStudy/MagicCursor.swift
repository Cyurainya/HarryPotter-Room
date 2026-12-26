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
        let image = ["svg", "png"].compactMap { extensionName in
            RoomAssets.bundle.url(forResource: "wand-cursor", withExtension: extensionName)
                .flatMap { NSImage(contentsOf: $0) }
        }.first ?? NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "魔杖")!
        image.size = NSSize(width: 32, height: 32)
        return NSCursor(image: image, hotSpot: NSPoint(x: 7, y: 7))
    }()
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: enabled ? Self.wand : .arrow)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
