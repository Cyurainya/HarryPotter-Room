import Foundation
import AppKit

struct StudyStoreTests {
    @MainActor func testDesktopPaste() throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let desktop = root.appendingPathComponent("Desktop")
        let folder = root.appendingPathComponent("Notes")
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        for dir in [desktop, folder] { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
        let file = folder.appendingPathComponent("文件.txt")
        try Data("new".utf8).write(to: file)
        let existing = desktop.appendingPathComponent("文件.txt")
        try Data("old".utf8).write(to: existing)
        expectTrue(board.writeObjects([file as NSURL, folder as NSURL]))
        let result = DesktopPaste.copy(DesktopPaste.files(from: board), into: desktop)
        expectEqual(result.copied.count, 2)
        expectTrue(result.failures.isEmpty)
        expectEqual(try Data(contentsOf: existing), Data("old".utf8))
        for url in [file, desktop.appendingPathComponent("文件 2.txt"),desktop.appendingPathComponent("Notes/文件.txt")] {
            expectEqual(try Data(contentsOf:url), Data("new".utf8))
        }
        expectEqual(DesktopPaste.copy([root], into: desktop).failures.count, 1)
        board.clearContents()
        board.setString("hello", forType: .string)
        expectTrue(DesktopPaste.files(from: board).isEmpty)
    }

    @MainActor func testDailyTasks() {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = StudyStore(directory: folder)
        let file = UUID()
        expectTrue(store.addTask("旧格式"))
        let legacy = store.data.tasks[0]
        let next = store.day(1)
        expectTrue(store.addTask("明天", on: next))
        expectTrue(store.addTask("昨日", fileID: file, on: store.day(-1)))
        expectTrue(store.addTask("已完成", on: store.day(-1)))
        store.toggleTask(store.data.tasks[3].id)
        expectEqual(store.tasks(on: store.today).map(\.id), [legacy.id])
        expectEqual(store.overdue.count, 1)
        let item = store.overdue[0]
        store.carryToToday(store.data.tasks)
        store.carryToToday([item])
        expectEqual(store.tasks(on: store.today).count, 2)
        expectEqual(store.tasks(on: store.day(-1)).count, 1)
        expectEqual(store.tasks(on: next).count, 1)
        expectFalse(store.editTask(item, title: "   "))
        expectTrue(store.editTask(item, title: "更新后的任务"))
        store.toggleTask(item.id)
        let stamp = store.data.tasks[2].completedAt
        expectTrue(store.editTask(item, title: "已完成的任务"))
        expectEqual(store.data.tasks[2].completedAt, stamp)
        expectTrue(store.data.tasks[2].isDone)
        store.toggleTask(item.id)
        let restored = StudyStore(directory: folder)
        expectEqual(restored.data.tasks[2].title, "已完成的任务")
        expectEqual(restored.data.tasks.count, 4)
        expectEqual(restored.data.tasks[2].fileID, file)
        expectEqual(restored.data.tasks[2].previousDays, [store.day(-1)])
        restored.tick(at: next)
        expectEqual(restored.tasks(on: restored.today).map(\.title), ["明天"])
        expectEqual(restored.overdue.map(\.id), [legacy.id, item.id])
    }

    func testSpells() {
        let circle: [CGPoint] = (0...40).map { i in
            let t = Double(i) * Double.pi / 20
            return CGPoint(x: 250 + 75*cos(t), y: 140 + 62*sin(t))
        }
        expectEqual(WandSpell.recognize(circle), .circle)
        expectEqual(WandSpell.recognize([0,13,27,0].map { circle[$0] }), .triangle)
        expectEqual(WandSpell.recognize([0,27,13,0].map { circle[$0] }), .triangle)
        expectEqual(WandSpell.recognize([0,16,32,8,24,0].map { circle[$0] }), .star)
        expectEqual(WandSpell.recognize([8,32,16,0,24,8].map { circle[$0] }), .star)
        let bolt = [CGPoint(x:65,y:0), CGPoint(x:0,y:87), CGPoint(x:76,y:78), CGPoint(x:12,y:165)]
        expectEqual(WandSpell.recognize(bolt), .lightning)
        expectEqual(WandSpell.recognize(bolt.reversed()), .lightning)
        expectNil(WandSpell.recognize((0...10).map { CGPoint(x:5*$0,y:12*$0) }))
        // Wide bolt traced from the reported screenshot.
        let wide = [(1390,400),(1163,690),(1144,712),(1156,714),(1400,710),(1700,710),(1741,714),(1570,918)]
            .map { CGPoint(x:$0.0,y:$0.1) }
        expectEqual(WandSpell.recognize(wide), .lightning)
        expectEqual(WandSpell.recognize(wide.reversed()), .lightning)
        expectEqual(WandSpell.recognize(wide.map { CGPoint(x:$0.x/2,y:900-$0.y/2) }), .lightning)
        expectNil(WandSpell.recognize([CGPoint(x:0,y:0),CGPoint(x:0,y:50),CGPoint(x:100,y:50),CGPoint(x:100,y:100)]))
        let loops = (0...80).map { i -> CGPoint in
            let t = Double(i) * .pi / 40 + 1
            return CGPoint(x: 130*sin(t), y: 51*sin(2*t))
        }
        expectEqual(WandSpell.recognize(loops), .infinity)
        expectEqual(WandSpell.recognize(loops.reversed()), .infinity)
        expectNil(WandSpell.recognize(Array(circle.prefix(20))))
        expectNil(WandSpell.recognize((0...30).map { CGPoint(x:$0,y:$0) }))
    }
    func testDeadlineAndPause() {
        let start = Date(timeIntervalSince1970: 1700000000)
        var session = FocusSession(taskID: nil,title: "读书",startedAt: start,planned: 1500,deadline: start.addingTimeInterval(1500))
        expectEqual(session.remaining(at: start.addingTimeInterval(600)),900)
        expectEqual(session.sandFraction(at: start), 1)
        expectEqual(session.sandFraction(at: start.addingTimeInterval(750)), 0.5)
        expectEqual(session.sandFraction(at: start.addingTimeInterval(1501)), 0)
        session.togglePause(at: start.addingTimeInterval(600))
        expectEqual(session.sandFraction(at: start.addingTimeInterval(5000)), 0.6)
        expectEqual(session.remaining(at: start.addingTimeInterval(5000)),900)
        expectTrue(session.isPaused)
        session.togglePause(at: start.addingTimeInterval(5000))
        expectEqual(session.remaining(at: start.addingTimeInterval(5200)),700)
        expectEqual(session.remaining(at: start.addingTimeInterval(10000)),0)
    }
    func testFormatting() {
        expectEqual(TimeInterval(1500).timerText,"25:00")
        expectEqual(TimeInterval(-1).timerText,"00:00")
        expectEqual(TimeInterval(1.01).timerText,"00:02")
    }
    func testCompletionPersistsOnceAndRequiresExplicitTaskCheck() async {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        await MainActor.run {
            let store = StudyStore(directory: folder),start = Date(timeIntervalSince1970: 1700000000)
            expectTrue(store.addTask("  阅读论文  "))
            expectEqual(store.data.tasks[0].title,"阅读论文")
            expectFalse(store.addTask("  "))
            let task = store.data.tasks[0]
            expectTrue(store.start(minutes: 1,taskID: task.id,at: start))
            expectFalse(store.start(minutes: 25,at: start))
            store.tick(at: start.addingTimeInterval(61))
            expectNil(store.data.session)
            expectEqual(store.data.records.count,1)
            expectEqual(store.data.records[0].elapsed,60)
            expectEqual(store.data.records[0].endedAt,start.addingTimeInterval(60))
            expectFalse(store.data.tasks[0].isDone)
            store.tick(at: start.addingTimeInterval(100))
            expectEqual(store.data.records.count,1)
            store.toggleTask(task.id)
            let restored = StudyStore(directory: folder)
            expectTrue(restored.data.tasks[0].isDone)
            expectEqual(restored.data.records.count,1)
        }
    }
    func testPausedSessionAndEarlyFinish() async {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        await MainActor.run {
            let store = StudyStore(directory: folder), start = Date(timeIntervalSince1970: 1700000000)
            expectTrue(store.start(minutes: 25,at: start))
            store.pause(at: start.addingTimeInterval(30))
            let restored = StudyStore(directory: folder)
            expectTrue(restored.data.session!.isPaused)
            let record = restored.finish(early: true,at: start.addingTimeInterval(1000))
            expectEqual(record?.elapsed,30)
            expectEqual(record?.completed,false)
        }
    }
    func testRestartAfterDeadline() async {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        await MainActor.run {
            let start = Date(timeIntervalSince1970: 1700000000),store = StudyStore(directory: folder)
            expectTrue(store.start(minutes: 25,at: start))
            let restored = StudyStore(directory: folder)
            restored.tick(at: start.addingTimeInterval(2000))
            expectEqual(restored.data.records.count,1)
            expectEqual(restored.data.records[0].elapsed,1500)
            expectEqual(restored.data.records[0].endedAt,start.addingTimeInterval(1500))
        }
    }
    func testMovesFilesWithDuplicateNames() async throws {
        let folder = temporaryDirectory(), source = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: source) }
        let first = source.appendingPathComponent("a"), second = source.appendingPathComponent("b")
        for directory in [first, second] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        let originals = [first, second].map { $0.appendingPathComponent("我的笔记.txt") }
        try Data("Lumos".utf8).write(to: originals[0])
        try Data("Nox".utf8).write(to: originals[1])
        let store = await MainActor.run { StudyStore(directory: folder) }
        await store.importFiles([originals[0], originals[0], originals[1]], shelf: 3)
        let stored = await MainActor.run { store.data.files.map { store.url(for: $0) } }
        expectEqual(stored.count, 2)
        expectNotEqual(stored[0], stored[1])
        expectEqual(try Data(contentsOf: stored[0]), Data("Lumos".utf8))
        expectEqual(try Data(contentsOf: stored[1]), Data("Nox".utf8))
        for original in originals { expectFalse(FileManager.default.fileExists(atPath: original.path)) }
        await MainActor.run {
            let restored = StudyStore(directory: folder)
            expectEqual(restored.data.files.count, 2)
            expectEqual(restored.data.files[0].name, "我的笔记.txt")
            expectEqual(restored.data.files[0].shelf, 3)
            expectNil(store.error)
            expectNil(store.message)
        }
        // Dragging a book between shelves only changes its placement.
        await store.importFiles([stored[0]], shelf: 0)
        await MainActor.run {
            expectEqual(store.data.files.count, 2)
            expectEqual(store.data.files[0].shelf, 0)
        }
        expectEqual(try Data(contentsOf: stored[0]), Data("Lumos".utf8))
    }
    @MainActor func testFireplace() async throws {
        let folder = temporaryDirectory(), desk = temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: desk)
        }
        let store = StudyStore(directory: folder)
        try FileManager.default.createDirectory(at: desk, withIntermediateDirectories: true)
        let a = desk.appendingPathComponent("A.txt"), b = desk.appendingPathComponent("B.txt")
        try Data("one".utf8).write(to:a)
        try Data("two".utf8).write(to:b)
        await store.importFiles([a])
        let book = store.data.files[0], source = store.url(for:book)
        store.addTask("read", fileID:book.id)
        let items = try store.hearthFiles([source,b,b])
        expectEqual(items.map(\.name), ["A.txt","B.txt"])
        expectEqual(try Data(contentsOf:source),Data("one".utf8))
        expectEqual(try Data(contentsOf:b),Data("two".utf8))
        expectNil(try? store.hearthFiles([desk]))
        expectNil(try? store.hearthFiles([folder.appendingPathComponent("study.json")]))
        expectEqual(store.trashConfirmed(items) { _ in throw CocoaError(.fileWriteNoPermission) },0)
        expectEqual(store.data.tasks[0].fileID,book.id)
        try FileManager.default.moveItem(at:b,to:a)
        try Data("replacement".utf8).write(to:b)
        let bin = desk.appendingPathComponent("bin")
        expectEqual(store.trashConfirmed(items) { try FileManager.default.moveItem(at:$0,to:bin) },1)
        expectEqual(try Data(contentsOf:b),Data("replacement".utf8))
        expectEqual(try Data(contentsOf:bin),Data("one".utf8))
        let saved = StudyStore(directory:folder)
        expectTrue(saved.data.files.isEmpty)
        expectNil(saved.data.tasks[0].fileID)
    }

    @MainActor func testReturnToDesktop() async throws {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = StudyStore(directory: folder)
        let desktop = folder.appendingPathComponent("Desktop")
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        let original = desktop.appendingPathComponent("笔记.txt")
        try Data("book".utf8).write(to: original)
        await store.importFiles([original])
        let book = store.data.files[0]
        store.addTask("读书", fileID: book.id)
        await store.returnToDesktop(book, desktop: desktop.appendingPathComponent("missing"))
        expectNotNil(store.error)
        expectEqual(store.data.files.count, 1)
        let catalog = folder.appendingPathComponent("study.json")
        let backup = folder.appendingPathComponent("backup")
        try FileManager.default.moveItem(at: catalog, to: backup)
        try FileManager.default.createDirectory(at: catalog, withIntermediateDirectories: false)
        await store.returnToDesktop(book, desktop: desktop)
        expectNotNil(store.error)
        expectEqual(try Data(contentsOf: store.url(for: book)), Data("book".utf8))
        expectFalse(FileManager.default.fileExists(atPath: original.path))
        try FileManager.default.removeItem(at: catalog)
        try FileManager.default.moveItem(at: backup, to: catalog)
        try Data("other".utf8).write(to: original)
        await store.returnToDesktop(book, desktop: desktop)
        expectNil(store.error)
        expectEqual(try Data(contentsOf: original), Data("other".utf8))
        expectEqual(try Data(contentsOf: desktop.appendingPathComponent("笔记 2.txt")), Data("book".utf8))
        let restored = StudyStore(directory: folder)
        expectTrue(restored.data.files.isEmpty)
        expectNil(restored.data.tasks[0].fileID)
    }

    func testMoveRollbackOnSaveFailure() async throws {
        let folder = temporaryDirectory(), source = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: source) }
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let original = source.appendingPathComponent("不能丢失.txt")
        try Data("Keep me".utf8).write(to: original)
        let store = await MainActor.run { StudyStore(directory: folder) }
        // A directory at the catalog path makes an atomic file write fail.
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("study.json"), withIntermediateDirectories: true)
        await store.importFiles([original])
        await MainActor.run { expectTrue(store.data.files.isEmpty); expectNotNil(store.error) }
        expectEqual(try Data(contentsOf: original), Data("Keep me".utf8))
        expectEqual(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("Files").path).count, 0)
    }
    func testPartialBatchAndMissingFiles() async throws {
        let folder = temporaryDirectory(), source = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: source) }
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let valid = source.appendingPathComponent("论文.pdf"), missing = source.appendingPathComponent("不存在.pdf")
        try Data("File bytes".utf8).write(to: valid)
        let link = source.appendingPathComponent("替身.pdf")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: valid)
        let store = await MainActor.run { StudyStore(directory: folder) }
        await store.importFiles([missing, source, link, valid], shelf: 2)
        await MainActor.run {
            expectEqual(store.data.files.count, 1)
            expectEqual(store.data.files[0].name, "论文.pdf")
            expectEqual(store.data.files[0].shelf, 2)
            expectNotNil(store.error)
        }
        expectTrue(FileManager.default.fileExists(atPath: source.path))
        expectFalse(FileManager.default.fileExists(atPath: valid.path))
    }
    func testRejectsDirectory() async throws {
        let folder = temporaryDirectory(),source = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: source) }
        try FileManager.default.createDirectory(at: source,withIntermediateDirectories: true)
        let store = await MainActor.run { StudyStore(directory: folder) }
        await store.importFiles([source])
        await MainActor.run { expectTrue(store.data.files.isEmpty); expectNotNil(store.error) }
    }
    func testCorruptStateNeverOverwrites() async throws {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder,withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("study.json"),content = Data("broken".utf8)
        try content.write(to: url)
        await MainActor.run {
            let store = StudyStore(directory: folder)
            expectNotNil(store.error)
            expectFalse(store.addTask("do not overwrite"))
        }
        expectEqual(try Data(contentsOf: url),content)
    }
    func testExportAndValidation() async throws {
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let output = folder.appendingPathComponent("export.json")
        await MainActor.run {
            let store = StudyStore(directory: folder)
            expectFalse(store.start(minutes: 0))
            expectFalse(store.start(minutes: 121))
            expectTrue(store.addTask("完成测试"))
            store.export(to: output)
        }
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: output)) as? [String:Any]
        expectEqual((object?["tasks"] as? [[String:Any]])?.count,1)
    }
    private func temporaryDirectory() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("MagicStudyTests-\(UUID().uuidString)") }
}

private func expectEqual<T: Equatable>(_ lhs: T,_ rhs: T, file: StaticString = #file,line: UInt = #line) { precondition(lhs == rhs, "Expected \(rhs), got \(lhs)",file: file,line: line) }
private func expectNotEqual<T: Equatable>(_ lhs: T,_ rhs: T, file: StaticString = #file,line: UInt = #line) { precondition(lhs != rhs,"Values should differ",file: file,line: line) }
private func expectTrue(_ value: Bool, file: StaticString = #file,line: UInt = #line) { precondition(value,file: file,line: line) }
private func expectFalse(_ value: Bool, file: StaticString = #file,line: UInt = #line) { precondition(!value,file: file,line: line) }
private func expectNil<T>(_ value: T?, file: StaticString = #file,line: UInt = #line) { precondition(value == nil,file: file,line: line) }
private func expectNotNil<T>(_ value: T?, file: StaticString = #file,line: UInt = #line) { precondition(value != nil,file: file,line: line) }
@main struct NativeChecks {
    static func main() async throws {
        let checks = StudyStoreTests()
        checks.testSpells(); print("PASS lightning, infinity, circle, triangles, stars and rejected strokes")
        try checks.testDesktopPaste(); print("PASS desktop clipboard, duplicates and folders")
        checks.testDailyTasks(); print("PASS daily pages, manual carryover, midnight and restart")
        checks.testDeadlineAndPause(); print("PASS deadline, pause and resume")
        checks.testFormatting(); print("PASS timer formatting")
        await checks.testCompletionPersistsOnceAndRequiresExplicitTaskCheck(); print("PASS completion, persistence and task state")
        await checks.testPausedSessionAndEarlyFinish(); print("PASS paused restore and early finish")
        await checks.testRestartAfterDeadline(); print("PASS deadline restore after restart")
        try await checks.testMovesFilesWithDuplicateNames(); print("PASS file moves, duplicate names, deduplication and book relocation")
        try await checks.testFireplace(); print("PASS fireplace confirmation, rollback and replacement")
        try await checks.testReturnToDesktop(); print("PASS desktop return, collisions and rollback")
        try await checks.testMoveRollbackOnSaveFailure(); print("PASS restore originals after catalog save failure")
        try await checks.testPartialBatchAndMissingFiles(); print("PASS partial batches, missing files and symlink rejection")
        try await checks.testRejectsDirectory(); print("PASS reject directories")
        try await checks.testCorruptStateNeverOverwrites(); print("PASS preserve corrupt state")
        try await checks.testExportAndValidation(); print("PASS JSON export and duration validation")
        ShelfLayoutChecks.run(); print("PASS shelf layout")
        print("All 17 native checks passed.")
    }
}
