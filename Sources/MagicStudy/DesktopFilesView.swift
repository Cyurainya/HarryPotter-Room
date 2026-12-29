import AppKit
import SwiftUI
import Darwin

@MainActor final class DesktopFiles: ObservableObject {
    @Published private(set) var urls: [URL] = []
    private var watcher: DispatchSourceFileSystemObject?
    let directory: URL

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--desktop-dir"), arguments.indices.contains(index + 1) {
            directory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        } else {
            directory = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        }
    }

    private var scanning = false
    private var needsRefresh = false
    private var subscribing = false

    private var copying = false

    func paste(_ urls: [URL], store: StudyStore) {
        guard !urls.isEmpty else { store.message = "请先在 Finder 中拷贝文件。"; return }
        guard !copying else { store.message = "正在复制到桌面…"; return }
        copying = true
        Task {
            defer { copying = false }
            let result = await Task.detached(priority: .userInitiated) { [directory] in
                DesktopPaste.copy(urls, into: directory)
            }.value
            if !result.copied.isEmpty {
                refresh()
                store.message = "已复制到桌面 · \(result.copied.count) 项"
            }
            if !result.failures.isEmpty {
                store.error = "以下项目未能粘贴，请检查桌面访问权限。\n" + result.failures.joined(separator: "\n")
            }
        }
    }

    func start() {
        guard watcher == nil, !subscribing else { return }
        subscribing = true
        Task { [weak self, directory] in
            let descriptor = await Task.detached(priority: .utility) {
                open(directory.path, O_EVTONLY)
            }.value
            guard let self else {
                if descriptor >= 0 { close(descriptor) }
                return
            }
            self.subscribing = false
            self.watch(descriptor)
            self.refresh()
        }
    }

    private func watch(_ descriptor: Int32) {
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
            eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in self?.refresh() }
        source.setCancelHandler { close(descriptor) }
        watcher = source
        source.resume()
    }

    func refresh() {
        guard !scanning else { needsRefresh = true; return }
        scanning = true
        Task { [weak self, directory] in
            let next = await Task.detached(priority: .utility) { Self.files(in: directory) }.value
            guard let self else { return }
            if let next, next != urls { urls = next }
            scanning = false
            if needsRefresh { needsRefresh = false; refresh() }
        }
    }

    nonisolated private static func files(in directory: URL) -> [URL]? {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { return nil }
        return contents.filter {
            guard let info = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]) else { return false }
            return (info.isRegularFile == true || info.isDirectory == true) && info.isSymbolicLink != true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    deinit { watcher?.cancel() }
}

/// Native selection and pasteboard writers preserve Finder-style multi-file
/// dragging, including Command-click and selection rectangles.
struct DesktopFilesView: NSViewRepresentable {
    let urls: [URL]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 100, height: 106)
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 8
        let collection = DesktopCollection()
        collection.collectionViewLayout = layout
        collection.backgroundColors = [.clear]
        collection.isSelectable = true
        collection.allowsMultipleSelection = true
        collection.register(DesktopFileItem.self, forItemWithIdentifier: DesktopFileItem.identifier)
        collection.dataSource = context.coordinator
        collection.delegate = context.coordinator
        collection.setDraggingSourceOperationMask(.move, forLocal: false)
        collection.setDraggingSourceOperationMask(.move, forLocal: true)
        collection.setAccessibilityLabel("桌面文件，可多选后拖入书架")
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = collection
        context.coordinator.collection = collection
        return scroll
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.urls != urls else { return }
        let selected = Set(coordinator.collection?.selectionIndexPaths.compactMap {
            coordinator.urls.indices.contains($0.item) ? coordinator.urls[$0.item] : nil
        } ?? [])
        coordinator.urls = urls
        coordinator.collection?.reloadData()
        coordinator.collection?.selectionIndexPaths = Set(urls.enumerated().compactMap {
            selected.contains($0.element) ? IndexPath(item: $0.offset, section: 0) : nil
        })
    }

    final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        var urls: [URL] = []
        weak var collection: NSCollectionView?

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { urls.count }

        func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: DesktopFileItem.identifier, for: indexPath)
            let url = urls[indexPath.item]
            item.imageView?.image = NSWorkspace.shared.icon(forFile: url.path)
            item.textField?.stringValue = url.lastPathComponent
            item.view.setAccessibilityLabel(url.lastPathComponent)
            return item
        }

        func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> NSPasteboardWriting? {
            urls[indexPath.item] as NSURL
        }
    }
}

private final class DesktopCollection: NSCollectionView {
    @objc func copy(_ sender: Any?) {
        guard let coordinator = dataSource as? DesktopFilesView.Coordinator else { return }
        let urls = selectionIndexPaths.sorted().compactMap {
            coordinator.urls.indices.contains($0.item) ? coordinator.urls[$0.item] as NSURL : nil
        }
        guard !urls.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls)
    }
}

private final class DesktopFileItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("DesktopFile")

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 106))
        view.wantsLayer = true
        view.layer?.cornerRadius = 5
        let icon = NSImageView(frame: NSRect(x: 26, y: 49, width: 48, height: 48))
        icon.imageScaling = .scaleProportionallyUpOrDown
        let name = NSTextField(wrappingLabelWithString: "")
        name.frame = NSRect(x: 3, y: 3, width: 94, height: 42)
        name.font = .systemFont(ofSize: 11, weight: .medium)
        name.textColor = .white
        name.alignment = .center
        name.maximumNumberOfLines = 3
        name.lineBreakMode = .byTruncatingMiddle
        name.isSelectable = false
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        name.shadow = shadow
        view.addSubview(icon)
        view.addSubview(name)
        imageView = icon
        textField = name
    }

    override var isSelected: Bool {
        didSet { view.layer?.backgroundColor = isSelected ? NSColor.selectedContentBackgroundColor.withAlphaComponent(0.8).cgColor : NSColor.clear.cgColor }
    }
}
