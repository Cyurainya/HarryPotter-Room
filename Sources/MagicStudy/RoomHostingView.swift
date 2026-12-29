import AppKit
import SwiftUI

/// Receive Finder's native file pasteboard at the room's hosting view. This
/// also covers drops over SwiftUI buttons and the artwork's cropped edges.
@MainActor final class RoomHostingView: NSHostingView<RoomView> {
    private let store: StudyStore
    private let actions: RoomActions

    required init(rootView: RoomView) {
        self.store = rootView.store
        self.actions = rootView.actions
        super.init(rootView: rootView)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    // SwiftUI rebuilds drag registrations when its view graph changes. Keep
    // the native destination registered after books or hover states update.
    override func registerForDraggedTypes(_ newTypes: [NSPasteboard.PasteboardType]) {
        super.registerForDraggedTypes(Array(Set(newTypes + [.fileURL])))
    }

    override func unregisterDraggedTypes() {
        super.unregisterDraggedTypes()
        super.registerForDraggedTypes([.fileURL])
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { proposal(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { proposal(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { resetDrop() }
    override func draggingEnded(_ sender: NSDraggingInfo) { resetDrop() }

    private func resetDrop() {
        actions.targetShelf = nil
        actions.overFire = false
    }

    private func overFire(_ sender: NSDraggingInfo) -> Bool {
        let p = topLeft(sender)
        let scale = max(bounds.width/1264, bounds.height/840)
        guard scale > 0 else { return false }
        let size = CGSize(width:1264*scale, height:840*scale)
        return ShelfLayout.isFire(CGPoint(x:p.x-bounds.midX+size.width/2,
                                         y:p.y-bounds.midY+size.height/2), artwork:size)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        !store.importing && actions.fireFiles.isEmpty && (overFire(sender) || shelf(for: sender) != nil) && !urls(from: sender).isEmpty
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { resetDrop() }
        guard !store.importing, actions.fireFiles.isEmpty else { return false }
        let urls = urls(from: sender)
        guard !urls.isEmpty else { return false }
        if overFire(sender) {
            do {
                actions.fireFiles = try store.hearthFiles(urls)
                actions.enterRoom?()
                return true
            } catch {
                store.error = "壁炉仅接收可访问的普通文件，请检查文件夹、链接或受保护文件。"
                return false
            }
        }
        guard let shelf = shelf(for: sender) else { return false }
        Task { @MainActor in await store.importFiles(urls, shelf: shelf) }
        return true
    }

    private func proposal(_ sender: NSDraggingInfo) -> NSDragOperation {
        let shelf = shelf(for: sender)
        let fire = overFire(sender)
        guard !store.importing, actions.fireFiles.isEmpty, fire || shelf != nil,
              sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) else { resetDrop(); return [] }
        if actions.targetShelf != shelf { actions.targetShelf = shelf }
        if actions.overFire != fire { actions.overFire = fire }
        return .move
    }

    private func urls(from sender: NSDraggingInfo) -> [URL] {
        (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).filter(\.isFileURL)
    }

    private func topLeft(_ sender: NSDraggingInfo) -> CGPoint {
        let point = convert(sender.draggingLocation, from: nil)
        return CGPoint(x: point.x - bounds.minX,
                              y: isFlipped ? point.y - bounds.minY : bounds.maxY - point.y)
    }

    private func shelf(for sender: NSDraggingInfo) -> Int? {
        ShelfLayout.shelf(atViewport: topLeft(sender), size: bounds.size)
    }
}
