import AppKit
import SwiftUI
import Combine
import UniformTypeIdentifiers

@main struct MagicStudyMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var store: StudyStore!
    private let actions = RoomActions()
    private var room: NSWindow!
    private var workspace: NSWindow?
    private var status: NSStatusItem?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var preview = false
    private var snapshot: String?
    private var alertVisible = false
    // Sit just above Finder's desktop icon layer so the room remains interactive
    // for clicks and file drags, while ordinary application windows stay above it.
    private var desktopLevel: NSWindow.Level { .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow))) }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = ProcessInfo.processInfo.arguments
        preview = arguments.contains("--preview")
        func value(_ key: String) -> String? { guard let index = arguments.firstIndex(of: key), arguments.indices.contains(index+1) else { return nil }; return arguments[index+1] }
        snapshot = value("--snapshot")
        var directory = value("--data-dir").map { URL(fileURLWithPath: $0, isDirectory: true) }
        if snapshot != nil && directory == nil { directory = FileManager.default.temporaryDirectory.appendingPathComponent("MagicStudy-Snapshot-\(UUID().uuidString)") }
        NSApp.setActivationPolicy(preview ? .regular : .accessory)
        store = StudyStore(directory: directory)
        actions.showWorkspace = { [weak self] in self?.showWorkspace() }
        actions.enterRoom = { [weak self] in self?.enterRoom() }
        actions.leaveRoom = { [weak self] in self?.returnDesktop() }
        actions.chooseFiles = { [weak self] in self?.chooseFiles() }
        actions.exportRecords = { [weak self] in self?.exportRecords() }
        installMainMenu()
        makeRoom()
        if snapshot != nil { renderSnapshot(section: value("--section")); return }
        installStatus()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in Task { @MainActor in self?.store.tick(); self?.updateStatus() } }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        store.$completion.compactMap { $0 }.sink { [weak self] _ in if self?.store.data.settings.sound == true { NSSound.beep() } }.store(in: &cancellables)
        store.$error.compactMap { $0 }.sink { [weak self] text in DispatchQueue.main.async { self?.showError(text) } }.store(in: &cancellables)
        store.tick()
        if preview { room.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
        else { room.orderBack(nil) }
        if arguments.contains("--workspace") { showWorkspace() }
    }
    private func makeRoom() {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let test = preview || snapshot != nil
        let rect = test ? NSRect(x: 0,y: 0,width: 1440,height: 957) : screen.frame
        let style: NSWindow.StyleMask = preview ? [.titled,.closable,.miniaturizable,.resizable] : [.borderless]
        room = DesktopWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        room.title = "magic-room"; room.identifier = .init("MagicStudyRoom")
        room.backgroundColor = NSColor(calibratedRed: 0.12,green: 0.085,blue: 0.06,alpha: 1)
        room.isOpaque = true; room.hasShadow = preview; room.isReleasedWhenClosed = false
        room.acceptsMouseMovedEvents = true; room.delegate = self; room.appearance = NSAppearance(named: .darkAqua)
        if !test { room.level = desktopLevel; room.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]; room.hidesOnDeactivate = false }
        setRoomContent(screen: screen, testing: test)
        if preview { room.center(); room.minSize = NSSize(width: 1100,height: 750) }
    }
    private func setRoomContent(screen: NSScreen, testing: Bool) {
        let top = testing ? CGFloat(0) : max(0,screen.frame.maxY-screen.visibleFrame.maxY)
        let bottom = testing ? CGFloat(8) : max(12,screen.visibleFrame.minY-screen.frame.minY)
        let root = RoomView(store: store,actions: actions,desktop: !preview,topInset: top,bottomInset: bottom)
        room.contentView = NSHostingView(rootView: root)
    }
    private func showWorkspace() {
        lowerRoom()
        if workspace == nil {
            let window = NSWindow(contentRect: NSRect(x: 0,y: 0,width: 960,height: 700), styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
            window.title = "magic-room"; window.identifier = .init("MagicStudyWorkspace")
            window.titlebarAppearsTransparent = true; window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua); window.minSize = NSSize(width: 820,height: 600)
            window.contentView = NSHostingView(rootView: WorkspaceView(store: store,actions: actions)); window.center()
            workspace = window
        }
        NSApp.activate(ignoringOtherApps: true); workspace?.makeKeyAndOrderFront(nil)
    }
    @objc private func enterRoom() {
        workspace?.orderOut(nil)
        if !preview { room.level = .normal; actions.editingDesktop = true }
        room.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if let view = room.contentView { room.invalidateCursorRects(for: view) }
    }
    private func lowerRoom() {
        if !preview { actions.editingDesktop = false; room.level = desktopLevel; room.orderBack(nil) }
    }
    @objc private func returnDesktop() {
        lowerRoom()
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
    }
    func windowDidResignKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === room, actions.editingDesktop else { return }; lowerRoom()
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { if sender === room && preview { NSApp.terminate(nil) }; return sender !== room || preview }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { enterRoom(); return true }
    func applicationWillTerminate(_ notification: Notification) { timer?.invalidate() }
    @objc private func screenChanged() {
        guard !preview, let screen = NSScreen.main else { return }
        room.setFrame(screen.frame,display: true); setRoomContent(screen: screen,testing: false)
    }
    @objc private func woke() { store.tick() }
    @objc private func chooseFiles() {
        let panel = NSOpenPanel(); panel.title = "让文件成为一本书"; panel.prompt = "收入书架"
        panel.message = "保存独立副本，原文件保持不变。"; panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        if let workspace, workspace.isVisible {
            panel.beginSheetModal(for: workspace) { [weak self] response in guard response == .OK else { return }; Task { @MainActor in await self?.store.importFiles(panel.urls) } }
        } else {
            panel.begin { [weak self] response in guard response == .OK else { return }; Task { @MainActor in await self?.store.importFiles(panel.urls) } }
        }
    }
    @objc private func exportRecords() {
        let panel = NSSavePanel(); panel.title = "导出专注手记"; panel.nameFieldStringValue = "magic-room-专注手记.json"; panel.allowedContentTypes = [.json]
        if let workspace,workspace.isVisible {
            panel.beginSheetModal(for: workspace) { [weak self] response in if response == .OK,let url = panel.url { self?.store.export(to: url) } }
        } else { panel.begin { [weak self] response in if response == .OK,let url = panel.url { self?.store.export(to: url) } } }
    }
    private func installStatus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "sparkles",accessibilityDescription: "magic-room")
        item.button?.imagePosition = .imageLeading; item.button?.toolTip = "magic-room · 进入桌面书房"
        let menu = NSMenu(); menu.delegate = self; item.menu = menu; status = item; rebuildMenu()
    }
    func menuWillOpen(_ menu: NSMenu) { rebuildMenu() }
    private func rebuildMenu() {
        guard let menu = status?.menu else { return }; menu.removeAllItems()
        let title = NSMenuItem(title: "magic-room",action: nil,keyEquivalent: ""); title.isEnabled = false; menu.addItem(title)
        if let session = store.data.session { let row = NSMenuItem(title: "\(session.isPaused ? "已暂停" : "专注中") · \(session.remaining().timerText) · \(session.title)",action: nil,keyEquivalent: ""); row.isEnabled = false; menu.addItem(row) }
        menu.addItem(.separator()); add("进入书房",#selector(enterRoom),"0",menu); add("回到桌面",#selector(returnDesktop),"",menu)
        menu.addItem(.separator()); add("文件入架…",#selector(menuImport),"o",menu); add("羊皮纸待办…",#selector(menuTasks),"1",menu)
        add("沙漏专注…",#selector(menuFocus),"2",menu); add("专注手记…",#selector(menuRecords),"3",menu)
        menu.addItem(.separator()); add("书房设置…",#selector(menuSettings),",",menu); add("退出magic-room",#selector(quit),"q",menu)
    }
    private func add(_ title: String,_ selector: Selector,_ key: String,_ menu: NSMenu) { let item = NSMenuItem(title: title,action: selector,keyEquivalent: key); item.target = self; menu.addItem(item) }
    private func updateStatus() { status?.button?.title = store.data.session.map { " "+$0.remaining(at: store.now).timerText } ?? "" }
    @objc private func menuImport() { actions.open(.files); chooseFiles() }
    @objc private func menuTasks() { actions.open(.tasks) }
    @objc private func menuFocus() { actions.open(.focus) }
    @objc private func menuRecords() { actions.open(.records) }
    @objc private func menuSettings() { actions.open(.settings) }
    @objc private func quit() { NSApp.terminate(nil) }
    private func installMainMenu() {
        let menu = NSMenu(),app = NSMenuItem(),appMenu = NSMenu(); app.submenu = appMenu
        add("书房设置…",#selector(menuSettings),",",appMenu); appMenu.addItem(.separator()); add("退出magic-room",#selector(quit),"q",appMenu); menu.addItem(app)
        let edit = NSMenuItem(); edit.title = "编辑"; let editMenu = NSMenu(title: "编辑"); edit.submenu = editMenu
        for (title,selector,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            editMenu.addItem(NSMenuItem(title: title,action: NSSelectorFromString(selector),keyEquivalent: key))
        }
        menu.addItem(edit); NSApp.mainMenu = menu
    }
    private func showError(_ text: String) {
        guard !alertVisible else { return }; alertVisible = true
        let alert = NSAlert(); alert.messageText = "书房提示"; alert.informativeText = text; alert.addButton(withTitle: "知道了"); alert.alertStyle = .warning
        let window = workspace?.isVisible == true ? workspace : (room.isKeyWindow ? room : nil)
        if let window { alert.beginSheetModal(for: window) { [weak self] _ in self?.store.error = nil; self?.alertVisible = false } }
        else { NSApp.activate(ignoringOtherApps: true); alert.runModal(); store.error = nil; alertVisible = false }
    }
    private func renderSnapshot(section: String?) {
        var window = room!
        if let section, let parsed = RoomSection.allCases.first(where: { $0.id == section || String(describing: $0) == section }) { actions.section = parsed; showWorkspace(); window = workspace! }
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now()+1.5) { [weak self] in
            guard let self,let path = self.snapshot,let view = window.contentView else { NSApp.terminate(nil); return }
            view.layoutSubtreeIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds,to: bitmap)
                if let data = bitmap.representation(using: .png,properties: [:]) { try? data.write(to: URL(fileURLWithPath: path)); print("Native snapshot saved to \(path)") }
            }
            NSApp.terminate(nil)
        }
    }
}
