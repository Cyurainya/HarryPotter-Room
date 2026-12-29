import Foundation

struct LibraryFile: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    let storedName: String
    let size: Int64
    let addedAt: Date
    var shelf: Int
    var fileExtension: String { URL(fileURLWithPath: name).pathExtension.lowercased() }
}
struct Todo: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var isDone = false
    var createdAt = Date()
    var completedAt: Date?
    var fileID: UUID?
    var scheduledFor: Date?
    var previousDays: [Date]?
    var day: Date { Calendar.current.startOfDay(for: scheduledFor ?? createdAt) }
}
struct FocusSession: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    let taskID: UUID?
    let title: String
    let startedAt: Date
    let planned: TimeInterval
    var deadline: Date?
    var pausedRemaining: TimeInterval?
    var isPaused: Bool { deadline == nil }
    func remaining(at date: Date = Date()) -> TimeInterval {
        max(0, deadline.map { $0.timeIntervalSince(date) } ?? pausedRemaining ?? 0)
    }
    func sandFraction(at date: Date) -> Double {
        guard planned > 0 else { return 0 }
        return min(1, max(0, remaining(at: date) / planned))
    }
    mutating func togglePause(at date: Date) {
        if let deadline {
            pausedRemaining = max(0, deadline.timeIntervalSince(date))
            self.deadline = nil
        } else {
            deadline = date.addingTimeInterval(pausedRemaining ?? 0)
            pausedRemaining = nil
        }
    }
}
struct FocusRecord: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let taskID: UUID?
    let title: String
    let startedAt: Date
    let endedAt: Date
    let elapsed: TimeInterval
    let planned: TimeInterval
    let completed: Bool
}
struct RoomSettings: Codable, Equatable {
    var wand = true
    var hints = false
    var sound = true
}
struct StudyData: Codable, Equatable {
    var version = 1
    var files: [LibraryFile] = []
    var tasks: [Todo] = []
    var records: [FocusRecord] = []
    var session: FocusSession?
    var settings = RoomSettings()
}
extension TimeInterval {
    var timerText: String {
        let seconds = max(0, Int(ceil(self)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    var durationText: String {
        let seconds = max(0, Int(self))
        return seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) 分 \(seconds % 60) 秒"
    }
}

struct HearthFile: Identifiable {
    let url: URL
    let name: String
    let bookID: UUID?
    let identity: Data
    var id: URL { url }

    static func identity(of url: URL) throws -> Data {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileResourceIdentifierKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let key = info.fileResourceIdentifier else { throw CocoaError(.fileReadUnsupportedScheme) }
        return try NSKeyedArchiver.archivedData(withRootObject: key, requiringSecureCoding: false)
    }
}
