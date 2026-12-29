import AppKit

/// Changes the cursor only while the pointer is inside the room. Returning nil
/// from hitTest keeps SwiftUI controls, drag-and-drop, and text editing intact.
final class WandCursorView: NSView {
    var enabled = true {
        didSet {
            guard oldValue != enabled else { return }
            if enabled { refreshCursorUnderPointer() } else { releaseWand() }
        }
    }

    private var tracking: NSTrackingArea?
    private var ownershipCheck: Timer?
    private var menuOpen = false

    static let wand: NSCursor = {
        let image = RoomAssets.bundle.url(forResource: "wand-cursor", withExtension: "png", subdirectory: "Resources")
            .flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "魔杖")!

        // NSCursor measures its hot spot from the image’s top left.
        image.size = NSSize(width: 48, height: 48)
        return NSCursor(image: image, hotSpot: NSPoint(x: 6, y: 6))
    }()

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window is DesktopWindow else { stopTracking(); return }
        let center = NotificationCenter.default
        center.removeObserver(self)
        center.addObserver(self, selector: #selector(menuChanged(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(menuChanged(_:)), name: NSMenu.didEndTrackingNotification, object: nil)
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
                     NSWindow.didResignKeyNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didChangeOcclusionStateNotification, NSWindow.didChangeScreenNotification] {
            center.addObserver(self, selector: #selector(syncPointer), name: name, object: nil)
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.removeObserver(self)
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(syncPointer), name: name, object: nil)
        }
        // A stationary pointer receives no enter event when another app uncovers
        // this desktop window. Reconcile ownership without resetting a live cursor.
        ownershipCheck?.invalidate()
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                self.reconcileOwnership()
            }
        }
        timer.tolerance = 0.025
        RunLoop.main.add(timer, forMode: .common)
        ownershipCheck = timer
        if sprite.superview == nil {
            sprite.image = RoomAssets.bundle.url(forResource: "wand-cursor", withExtension: "png", subdirectory: "Resources")
                .flatMap { NSImage(contentsOf: $0) } ?? Self.wand.image
            sprite.frame = CGRect(x: 0, y: 0, width: 48, height: 48)
            sprite.wantsLayer = true
            sprite.layer?.zPosition = 100
            sprite.layer?.shadowColor = NSColor.orange.cgColor
            sprite.layer?.shadowOffset = .zero
            sprite.layer?.shadowRadius = 2.5
            sprite.layer?.shadowOpacity = 0.78
            sprite.isHidden = true
            addSubview(sprite)
        }
        // inVisibleRect follows layout changes without replacing the tracking area.
        if tracking == nil {
            let area = NSTrackingArea(rect: .zero,
                options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .inVisibleRect],
                owner: self, userInfo: nil)
            addTrackingArea(area)
            tracking = area
        }
        syncPointer()
    }

    override func mouseMoved(with event: NSEvent) {
        guard window?.isKeyWindow != true else { return }
        applyCursor(at: event.locationInWindow, moving: true)
    }

    override func cursorUpdate(with event: NSEvent) {
        if !applyCursor(at: event.locationInWindow) { super.cursorUpdate(with: event) }
    }

    override func mouseEntered(with event: NSEvent) {
        applyCursor(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        // Overlapping windows generate exits even inside the room’s frame.
        if !visibleRect.contains(convert(event.locationInWindow, from: nil)) { releaseWand() }
        else { refreshCursorUnderPointer() }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func stopTracking() {
        NotificationCenter.default.removeObserver(self)
        if let tracking { removeTrackingArea(tracking); self.tracking = nil }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        ownershipCheck?.invalidate()
        ownershipCheck = nil
        menuOpen = false
        releaseWand()
    }

    private let sprite = NSImageView()
    private var showingWand = false

    @objc private func menuChanged(_ notification: Notification) {
        menuOpen = notification.name == NSMenu.didBeginTrackingNotification
        if menuOpen { releaseWand() } else { syncPointer() }
    }

    private func reconcileOwnership(force: Bool = false) {
        guard enabled, !menuOpen, let window else { return }
        if !stroke.isEmpty {
            if NSEvent.pressedMouseButtons == 0 { cancelStroke() } else { return }
        }
        guard NSEvent.pressedMouseButtons == 0 else { return }
        let screen = NSEvent.mouseLocation
        let location = window.convertPoint(fromScreen: screen)
        let point = convert(location, from: nil)
        guard window.isVisible, window.isOnActiveSpace, visibleRect.contains(point),
              NSWindow.windowNumber(at: screen, belowWindowWithWindowNumber: 0) == window.windowNumber else {
            if showingWand { releaseWand() }
            return
        }
        if !force && showingWand && !sprite.isHidden && sprite.frame.origin == spriteOrigin(point) { return }
        applyCursor(at: location)
    }

    private func spriteOrigin(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - 6, y: point.y - (isFlipped ? 6 : 42))
    }

    @objc private func syncPointer() {
        DispatchQueue.main.async { [weak self] in self?.refreshCursorUnderPointer() }
    }

    // Balance hide/unhide exactly once per stay in the room. System cursor
    // changes underneath the sprite must not trigger another hide.
    @objc func releaseWand() {
        cancelStroke()
        if showingWand {
            showingWand = false
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sprite.isHidden = true
            CATransaction.commit()
            NSCursor.unhide()
        }
        if NSCursor.current === Self.wand { NSCursor.arrow.set() }
    }

    @discardableResult
    func applyCursor(at location: CGPoint, moving: Bool = false) -> Bool {
        guard enabled, !menuOpen, window != nil, (NSEvent.pressedMouseButtons == 0 || !stroke.isEmpty) else { return false }
        let point = convert(location, from: nil)
        guard visibleRect.contains(point) else { return false }
        if stroke.isEmpty && isTextEntryView(view(atWindowPoint: location)) {
            releaseWand()
            NSCursor.iBeam.set()
            return true
        }
        // The desktop room normally isn't key. Its activeAlways tracking area
        // still gets events over exposed parts of the room.
        guard sprite.superview != nil else {
            releaseWand()
            Self.wand.set()
            return true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.setFrameOrigin(spriteOrigin(point))
        sprite.isHidden = false
        CATransaction.commit()
        if !showingWand {
            Self.wand.set()
            NSCursor.hide()
            showingWand = true
        }
        if moving { sparkle(at: point) }
        return true
    }

    var castSpell: ((WandSpell?) -> Void)?
    private var stroke: [CGPoint] = []
    private let trace = CAShapeLayer()
    private var ink = CGMutablePath()

    private func cancelStroke() {
        guard !stroke.isEmpty else { return }
        stroke.removeAll()
        ink = CGMutablePath()
        trace.removeFromSuperlayer()
    }

    func handleStroke(_ event: NSEvent) -> Bool {
        let location = event.locationInWindow
        let point = convert(location, from: nil)
        if event.type == .leftMouseDown {
            cancelStroke()
            guard enabled, castSpell != nil, event.modifierFlags.contains(.option),
                  visibleRect.contains(point), !isTextEntryView(view(atWindowPoint: location)),
                  let hit = view(atWindowPoint: location), hit is RoomHostingView else { return false }
            trace.fillColor = nil
            trace.strokeColor = NSColor(calibratedRed: 1, green: 0.85, blue: 0.45, alpha: 0.95).cgColor
            trace.lineWidth = 2
            trace.lineCap = .round
            trace.shadowColor = NSColor.orange.cgColor
            trace.shadowOpacity = 1
            trace.shadowRadius = 5
            trace.shadowOffset = .zero
            ink.move(to: point)
            trace.path = ink
            layer?.addSublayer(trace)
            stroke.append(point)
        } else if stroke.isEmpty { return false }
        if event.type == .leftMouseDragged {
            if let p = stroke.last, hypot(point.x-p.x,point.y-p.y) > 2 {
                stroke.append(point)
                ink.addLine(to: point)
                trace.path = ink
            }
            applyCursor(at: location, moving: true)
        } else if event.type == .leftMouseUp {
            let spell = WandSpell.recognize(stroke)
            cancelStroke()
            refreshCursorUnderPointer()
            castSpell?(spell)
        }
        return true
    }

    private var lastSpark = 0.0
    private func sparkle(at point: CGPoint) {
        let now = CACurrentMediaTime()
        guard now - lastSpark > 0.018, let layer,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        lastSpark = now
        emit(on: layer, at: point, radius: .random(in: 1.4...3.6),
             drift: CGPoint(x: .random(in: -11...11), y: isFlipped ? 14 : -14))
    }

    func cast(at location: CGPoint) {
        guard showingWand, let layer, !isTextEntryView(view(atWindowPoint: location)),
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let point = convert(location, from: nil)
        for i in 0..<9 {
            let angle = CGFloat(i) * 2 * .pi / 9 + .random(in: -0.18...0.18)
            let distance = CGFloat.random(in: 16...35)
            emit(on: layer, at: point, radius: .random(in: 2...4.8),
                 drift: CGPoint(x: cos(angle)*distance, y: sin(angle)*distance))
        }
    }

    private func emit(on layer: CALayer, at point: CGPoint, radius r: CGFloat, drift: CGPoint) {
        let spark = CAShapeLayer()
        let star = CGMutablePath()
        for n in 0..<8 {
            let angle = CGFloat(n) * .pi / 4
            let radius = n.isMultiple(of: 2) ? r : r * 0.31
            let p = CGPoint(x: cos(angle)*radius, y: sin(angle)*radius)
            if n == 0 { star.move(to: p) } else { star.addLine(to: p) }
        }
        star.closeSubpath()
        spark.path = star
        spark.fillColor = NSColor(calibratedRed: 1, green: 0.87, blue: 0.48, alpha: 1).cgColor
        spark.shadowColor = NSColor.orange.cgColor
        spark.shadowOpacity = 1
        spark.shadowRadius = 3
        spark.shadowOffset = .zero
        spark.shadowPath = star
        spark.position = point
        layer.addSublayer(spark)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.48)
        CATransaction.setCompletionBlock { spark.removeFromSuperlayer() }
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        spark.position = CGPoint(x: point.x + drift.x, y: point.y + drift.y)
        spark.transform = CATransform3DMakeScale(0.18, 0.18, 1)
        spark.opacity = 0
        CATransaction.commit()
    }

    func refreshCursorUnderPointer() {
        reconcileOwnership(force: true)
    }

    private func isTextEntryView(_ view: NSView?) -> Bool {
        var candidate = view
        while let current = candidate {
            if current is NSTextField || current is NSTextView { return true }
            candidate = current.superview
        }
        return false
    }

    private func view(atWindowPoint point: NSPoint) -> NSView? {
        guard let contentView = window?.contentView else { return nil }
        return contentView.hitTest(contentView.convert(point, from: nil))
    }
}
