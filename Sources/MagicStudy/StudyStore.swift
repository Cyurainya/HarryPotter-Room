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
    var today: Date { Calendar.current.startOfDay(for: now) }
    func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: today) ?? today
    }
    func tasks(on date: Date) -> [Todo] {
        let day = Calendar.current.startOfDay(for: date)
        return data.tasks.filter { $0.day == day }
    }
    var overdue: [Todo] {
        let start = today
        return data.tasks.filter { !$0.isDone && $0.day < start }
    }

    // Reassign the original task so file links and focus records keep the same ID.
    func carryToToday(_ tasks: [Todo]) {
        let ids = Set(tasks.map(\.id))
        let destination = today
        save { data in
            for index in data.tasks.indices {
                var task = data.tasks[index]
                guard ids.contains(task.id), !task.isDone, task.day < destination else { continue }
                task.previousDays = (task.previousDays ?? []) + [task.day]
                task.scheduledFor = destination
                data.tasks[index] = task
            }
        }
    }

    @discardableResult func addTask(_ title: String, fileID: UUID? = nil, on date: Date? = nil) -> Bool {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard !title.isEmpty else { return false }
        return save { $0.tasks.append(Todo(title: title, fileID: fileID, scheduledFor: date)) }
    }
    @discardableResult func editTask(_ task: Todo, title: String) -> Bool {
        let title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard !title.isEmpty, let index = data.tasks.firstIndex(where: { $0.id == task.id }) else { return false }
        return save { $0.tasks[index].title = title }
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
    /// Finder-style move. A failed catalog write restores moved files to their
    /// source paths, preserving the destination if restoration is impossible.
    func importFiles(_ urls: [URL], shelf: Int = 1) async {
        guard canWrite else { error = "数据读取异常，未移动任何文件。请先检查书房数据目录。"; return }
        guard !importing, !urls.isEmpty else { return }
        importing = true
        error = nil
        defer { importing = false }
        let targetShelf = ShelfLayout.visibleTier(forLegacyShelf: shelf)
        let destination = filesDirectory
        let existing = data.files
        let (files, origins, relocatedIDs, errors) = await Task.detached(priority: .userInitiated) {
            var files: [LibraryFile] = []
            var origins: [URL] = []
            var relocatedIDs: [UUID] = []
            var errors: [String] = []
            var seen = Set<URL>()
            for rawURL in urls {
                let url = rawURL.standardizedFileURL
                guard url.isFileURL, seen.insert(url).inserted else { continue }
                if let file = existing.first(where: { destination.appendingPathComponent($0.storedName).standardizedFileURL == url }) {
                    relocatedIDs.append(file.id)
                    continue
                }
                // Unindexed files already in storage must never be moved again.
                guard url.deletingLastPathComponent() != destination.standardizedFileURL else { continue }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let id = UUID(), ext = url.pathExtension
                let name = id.uuidString + (ext.isEmpty ? "" : "." + ext)
                let target = destination.appendingPathComponent(name)
                do {
                    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                    guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
                    try FileManager.default.moveItem(at: url, to: target)
                    files.append(LibraryFile(id: id, name: url.lastPathComponent, storedName: name,
                                             size: Int64(info.fileSize ?? 0), addedAt: Date(), shelf: targetShelf))
                    origins.append(url)
                } catch {
                    errors.append("\(url.lastPathComponent) · \(error.localizedDescription)")
                }
            }
            return (files, origins, relocatedIDs, errors)
        }.value
        if !files.isEmpty || !relocatedIDs.isEmpty {
            let saved = save {
                $0.files.append(contentsOf: files)
                for index in $0.files.indices where relocatedIDs.contains($0.files[index].id) {
                    $0.files[index].shelf = targetShelf
                }
            }
            if !saved {
                // Never delete a moved original, including when its source name
                // has been reused while the transfer was running.
                for (file, origin) in zip(files, origins) {
                    let stored = destination.appendingPathComponent(file.storedName)
                    do { try FileManager.default.moveItem(at: stored, to: origin) }
                    catch { self.error = (self.error ?? "保存失败。") + "\n文件保留在 \(stored.path)" }
                }
            }
        }
        if !errors.isEmpty {
            self.error = ([self.error].compactMap { $0 } + ["以下文件未入架，仍留在原处。暂不支持文件夹和替身。"] + errors).joined(separator: "\n")
        }
    }
    func url(for file: LibraryFile) -> URL { filesDirectory.appendingPathComponent(file.storedName) }
    func open(_ file: LibraryFile) {
        guard FileManager.default.fileExists(atPath: url(for: file).path) else { error = "找不到这份书架文件，请检查本机书架目录。"; return }
        if !NSWorkspace.shared.open(url(for: file)) { error = "未能打开文件，请在 Finder 中选择应用打开。" }
    }
    func reveal(_ file: LibraryFile) { NSWorkspace.shared.activateFileViewerSelecting([url(for: file)]) }
    private func unlist(_ id: UUID) -> Bool {
        save {
            $0.files.removeAll { $0.id == id }
            for i in $0.tasks.indices where $0.tasks[i].fileID == id { $0.tasks[i].fileID = nil }
        }
    }

    func returnToDesktop(_ file: LibraryFile, desktop: URL) async {
        guard !importing, canWrite, data.files.contains(where: { $0.id == file.id }) else { return }
        guard !file.name.isEmpty, !file.name.contains("/"), ![".", ".."].contains(file.name) else {
            error = "文件名无效，文件仍在书架中。"
            return
        }
        importing = true
        defer { importing = false }
        error = nil
        let source = url(for: file)
        do {
            let destination = try await Task.detached(priority: .userInitiated) {
                let name = file.name as NSString
                let suffix = name.pathExtension.isEmpty ? "" : "." + name.pathExtension
                var target = desktop.appendingPathComponent(file.name)
                var number = 2
                while FileManager.default.fileExists(atPath: target.path) {
                    target = desktop.appendingPathComponent("\(name.deletingPathExtension) \(number)\(suffix)")
                    number += 1
                }
                try FileManager.default.moveItem(at: source, to: target)
                return target
            }.value
            guard unlist(file.id) else {
                do { try FileManager.default.moveItem(at: destination, to: source) }
                catch { self.error = "书架索引保存失败，文件已保留在 \(destination.path)" }
                return
            }
            message = "已放回桌面 · \(destination.lastPathComponent)"
        } catch {
            self.error = "未能放回桌面，已保留书架记录。\n\(error.localizedDescription)"
        }
    }

    func hearthFiles(_ urls: [URL]) throws -> [HearthFile] {
        var seen = Set<URL>()
        var items: [HearthFile] = []
        let storage = directory.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        for raw in urls {
            let source = raw.standardizedFileURL
            guard seen.insert(source).inserted else { continue }
            let key = try HearthFile.identity(of: source)
            let resolved = source.resolvingSymlinksInPath().standardizedFileURL
            let book = data.files.first { url(for: $0).resolvingSymlinksInPath().standardizedFileURL == resolved }
            guard book != nil || !resolved.path.hasPrefix(storage) else { throw CocoaError(.fileWriteNoPermission) }
            items.append(HearthFile(url: source, name: book?.name ?? source.lastPathComponent, bookID: book?.id, identity: key))
        }
        return items
    }

    func trashConfirmed(_ items: [HearthFile], move: (URL) throws -> Void = {
        try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }) -> Int {
        guard !importing else { return 0 }
        var failures: [String] = []
        var count = 0
        for item in items {
            do {
                guard let current = try hearthFiles([item.url]).first,
                      current.identity == item.identity, current.bookID == item.bookID else {
                    failures.append(item.name + " · 文件已变化，请重新拖入")
                    continue
                }
                let previous = data
                if let id = item.bookID, !unlist(id) {
                    failures.append(item.name + " · 无法保存书架")
                    continue
                }
                do {
                    try move(item.url)
                    count += 1
                } catch {
                    if item.bookID != nil && !save({ $0 = previous }) {
                        failures.append(item.url.path + " · 书架记录恢复失败")
                    }
                    throw error
                }
            } catch { failures.append(item.name + " · " + error.localizedDescription) }
        }
        error = failures.isEmpty ? nil : "以下文件未移入废纸篓：\n" + failures.joined(separator: "\n")
        return count
    }

    func remove(_ file: LibraryFile) {
        guard !importing else { return }
        let previous = data
        guard unlist(file.id) else { return }
        do {
            if FileManager.default.fileExists(atPath: url(for: file).path) { try FileManager.default.trashItem(at: url(for: file), resultingItemURL: nil) }
            message = "书架文件已移入废纸篓。"
        } catch { _ = save { $0 = previous }; self.error = "未能移除文件。\n\(error.localizedDescription)" }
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
        // Idle and paused rooms only need a daily page change. A live timer
        // publishes once per displayed second, independent of deadline checks.
        if !Calendar.current.isDate(now, inSameDayAs: date) {
            now = date
        } else if let session = data.session, !session.isPaused,
                  ceil(session.remaining(at: now)) != ceil(session.remaining(at: date)) {
            now = date
        }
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
