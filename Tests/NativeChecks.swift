import Foundation

struct StudyStoreTests {
    func testDeadlineAndPause() {
        let start = Date(timeIntervalSince1970: 1700000000)
        var session = FocusSession(taskID: nil,title: "读书",startedAt: start,planned: 1500,deadline: start.addingTimeInterval(1500))
        expectEqual(session.remaining(at: start.addingTimeInterval(600)),900)
        session.togglePause(at: start.addingTimeInterval(600))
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
    func testIndependentCopiesWithDuplicateNames() async throws {
        let folder = temporaryDirectory(),source = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: source) }
        try FileManager.default.createDirectory(at: source,withIntermediateDirectories: true)
        let original = source.appendingPathComponent("我的笔记.txt")
        try Data("Lumos".utf8).write(to: original)
        let store = await MainActor.run { StudyStore(directory: folder) }
        await store.importFiles([original,original],shelf: 3)
        let copies = await MainActor.run { store.data.files.map { store.url(for: $0) } }
        expectEqual(copies.count,2)
        expectNotEqual(copies[0],copies[1])
        expectEqual(try Data(contentsOf: copies[0]),Data("Lumos".utf8))
        try Data("Updated".utf8).write(to: original)
        expectEqual(try Data(contentsOf: copies[0]),Data("Lumos".utf8))
        await MainActor.run {
            let restored = StudyStore(directory: folder)
            expectEqual(restored.data.files.count,2)
            expectEqual(restored.data.files[0].name,"我的笔记.txt")
            expectEqual(restored.data.files[0].shelf,3)
        }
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
        checks.testDeadlineAndPause(); print("PASS deadline, pause and resume")
        checks.testFormatting(); print("PASS timer formatting")
        await checks.testCompletionPersistsOnceAndRequiresExplicitTaskCheck(); print("PASS completion, persistence and task state")
        await checks.testPausedSessionAndEarlyFinish(); print("PASS paused restore and early finish")
        await checks.testRestartAfterDeadline(); print("PASS deadline restore after restart")
        try await checks.testIndependentCopiesWithDuplicateNames(); print("PASS independent file copies and duplicate names")
        try await checks.testRejectsDirectory(); print("PASS reject directories")
        try await checks.testCorruptStateNeverOverwrites(); print("PASS preserve corrupt state")
        try await checks.testExportAndValidation(); print("PASS JSON export and duration validation")
        print("All 9 native checks passed.")
    }
}
