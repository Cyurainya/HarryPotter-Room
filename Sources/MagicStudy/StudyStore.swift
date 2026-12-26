import Foundation
import Combine
import AppKit

@MainActor final class StudyStore: ObservableObject {
    @Published private(set) var data = StudyData()
    @Published var now = Date()
    @Published var message: String?
    @Published var error: String?
    @Published var importing = false
    @Published var completion: FocusRecord?
    let directory: URL
    let filesDirectory: URL
    private let stateURL: URL
    private var canWrite = true

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MagicStudy", isDirectory: true)
        filesDirectory = self.directory.appendingPathComponent("Files", isDirectory: true)
        stateURL = self.directory.appendingPathComponent("study.json")
        do {
            try FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: stateURL.path) {
                let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
                data = try decoder.decode(StudyData.self, from: Data(contentsOf: stateURL))
                guard data.version == 1 else { throw CocoaError(.fileReadCorruptFile) }
                guard data.files.allSatisfy({ $0.storedName == URL(fileURLWithPath: $0.storedName).lastPathComponent && !$0.storedName.hasPrefix(".") }) else { throw CocoaError(.fileReadCorruptFile) }
            }
        } catch {
            canWrite = false
            self.error = "未能读取书房数据。为保护原数据，本次不会覆盖保存。\n\(error.localizedDescription)\n\(stateURL.path)"
        }
    }
    @discardableResult private func save(_ change: (inout StudyData) -> Void) -> Bool {
        guard canWrite else { error = "数据读取异常，尚未保存修改。请先检查书房数据目录。"; return false }
        var next = data; change(&next)
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(next).write(to: stateURL, options: .atomic)
            data = next
            return true
        } catch { self.error = "保存失败，修改未生效。\n\(error.localizedDescription)"; return false }
    }
    @discardableResult func addTask(_ title: String, fileID: UUID? = nil) -> Bool {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard !title.isEmpty else { return false }
        return save { $0.tasks.append(Todo(title: title, fileID: fileID)) }
    }
    func editTask(_ task: Todo, title: String) {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard !title.isEmpty else { return }
        save { if let index = $0.tasks.firstIndex(where: { $0.id == task.id }) { $0.tasks[index].title = title } }
    }
    func toggleTask(_ id: UUID) {
        save {
            guard let index = $0.tasks.firstIndex(where: { $0.id == id }) else { return }
            $0.tasks[index].isDone.toggle()
            $0.tasks[index].completedAt = $0.tasks[index].isDone ? Date() : nil
        }
    }
    func deleteTask(_ id: UUID) { save { $0.tasks.removeAll { $0.id == id } } }
    func settings(_ change: (inout RoomSettings) -> Void) { save { change(&$0.settings) } }
    var orderedTasks: [Todo] { data.tasks.filter { !$0.isDone } + data.tasks.filter(\.isDone) }
    var todayRecords: [FocusRecord] { data.records.filter { Calendar.current.isDateInToday($0.endedAt) } }
    func move(_ file: LibraryFile, shelf: Int) {
        save { if let i = $0.files.firstIndex(where: { $0.id == file.id }) { $0.files[i].shelf = min(4, max(0, shelf)) } }
    }
    func importFiles(_ urls: [URL], shelf: Int = 1) async {
        guard canWrite else { error = "数据读取异常，请先检查书房数据目录。"; return }
        guard !importing else { message = "上一批文件还在入架，请稍后再拖入。"; return }
        guard !urls.isEmpty else { return }
        importing = true
        let destination = filesDirectory
        let (files, errors) = await Task.detached(priority: .userInitiated) {
            var files: [LibraryFile] = [], errors: [String] = []
            for url in urls {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let id = UUID(), ext = url.pathExtension
                let name = id.uuidString + (ext.isEmpty ? "" : "."+ext)
                let target = destination.appendingPathComponent(name)
                do {
                    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                    guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
                    try FileManager.default.copyItem(at: url, to: target)
                    files.append(LibraryFile(id: id, name: url.lastPathComponent, storedName: name, size: Int64(info.fileSize ?? 0), addedAt: Date(), shelf: min(4, max(0, shelf))))
                } catch {
                    // Only remove a partial copy with the newly allocated UUID.
                    try? FileManager.default.removeItem(at: target)
                    errors.append("\(url.lastPathComponent) · \(error.localizedDescription)")
                }
            }
            return (files, errors)
        }.value
        if !files.isEmpty {
            if save({ $0.files.append(contentsOf: files) }) { message = "\(files.count) 份文件已收入书架。原文件保持原样。" }
            else { for file in files { try? FileManager.default.removeItem(at: destination.appendingPathComponent(file.storedName)) } }
        }
        if !errors.isEmpty { error = "以下文件未入架。第一版支持普通文件，暂不支持文件夹和替身。\n" + errors.joined(separator: "\n") }
        importing = false
    }
    func url(for file: LibraryFile) -> URL { filesDirectory.appendingPathComponent(file.storedName) }
    func open(_ file: LibraryFile) {
        guard FileManager.default.fileExists(atPath: url(for: file).path) else { error = "找不到这份书架副本，可以从原位置重新添加。"; return }
        if !NSWorkspace.shared.open(url(for: file)) { error = "未能打开文件，请在 Finder 中选择应用打开。" }
    }
    func reveal(_ file: LibraryFile) { NSWorkspace.shared.activateFileViewerSelecting([url(for: file)]) }
    func remove(_ file: LibraryFile) {
        let previous = data
        guard save({
            $0.files.removeAll { $0.id == file.id }
            for i in $0.tasks.indices where $0.tasks[i].fileID == file.id { $0.tasks[i].fileID = nil }
        }) else { return }
        do {
            if FileManager.default.fileExists(atPath: url(for: file).path) { try FileManager.default.trashItem(at: url(for: file), resultingItemURL: nil) }
            message = "书架副本已移入废纸篓，原文件保持不变。"
        } catch { _ = save { $0 = previous }; self.error = "未能移除副本。\n\(error.localizedDescription)" }
    }
    @discardableResult func start(minutes: Int, taskID: UUID? = nil, at date: Date = Date()) -> Bool {
        guard (1...120).contains(minutes) else { error = "请输入 1 到 120 分钟。"; return false }
        guard data.session == nil else { error = "沙漏正在使用中，可以先继续或结束这次专注。"; return false }
        let task = data.tasks.first { $0.id == taskID }
        let seconds = Double(minutes*60)
        return save { $0.session = FocusSession(taskID: task?.id, title: task?.title ?? "自由专注", startedAt: date, planned: seconds, deadline: date.addingTimeInterval(seconds)) }
    }
    func pause(at date: Date = Date()) {
        guard let session = data.session else { return }
        if session.remaining(at: date) <= 0 { tick(at: date); return }
        save { $0.session?.togglePause(at: date) }; now = date
    }
    @discardableResult func finish(early: Bool, at date: Date = Date()) -> FocusRecord? {
        guard let session = data.session else { return nil }
        let remaining = session.remaining(at: date)
        guard early || remaining <= 0 else { return nil }
        let completed = remaining <= 0
        let record = FocusRecord(id: session.id, taskID: session.taskID, title: session.title, startedAt: session.startedAt,
            endedAt: completed ? session.deadline ?? date : date, elapsed: session.planned-remaining, planned: session.planned, completed: completed)
        if save({
            if !$0.records.contains(where: { $0.id == record.id }) { $0.records.insert(record, at: 0) }
            $0.session = nil
        }) {
            if completed { completion = record }
            return record
        }
        return nil
    }
    func tick(at date: Date = Date()) {
        now = date
        if let session = data.session, session.remaining(at: date) <= 0 { _ = finish(early: false, at: date) }
    }
    func export(to url: URL) {
        struct Export: Encodable { let exportedAt: Date; let tasks: [Todo]; let records: [FocusRecord] }
        do {
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601; encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(Export(exportedAt: Date(), tasks: data.tasks, records: data.records)).write(to: url, options: .atomic)
            message = "待办与专注记录已导出。"
        } catch { self.error = "导出失败。\n\(error.localizedDescription)" }
    }
}
