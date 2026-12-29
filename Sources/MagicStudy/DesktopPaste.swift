import AppKit

enum DesktopPaste {
    static func files(from board: NSPasteboard) -> [URL] {
        (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    static func copy(_ sources: [URL], into desktop: URL) -> (copied: [URL], failures: [String]) {
        let fm = FileManager.default
        var seen = Set<URL>()
        var copied: [URL] = []
        var failures: [String] = []
        for source in sources where source.isFileURL && seen.insert(source.standardizedFileURL).inserted {
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            do {
                let info = try source.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
                let folder = info.isDirectory == true
                guard info.isSymbolicLink != true, folder || info.isRegularFile == true else {
                    throw CocoaError(.fileReadUnsupportedScheme)
                }
                if folder {
                    let path = desktop.resolvingSymlinksInPath().standardizedFileURL.path
                    let root = source.resolvingSymlinksInPath().standardizedFileURL.path
                    guard root != "/", root != path, !path.hasPrefix(root + "/") else {
                        throw CocoaError(.fileWriteInvalidFileName)
                    }
                }
                let ext = folder ? "" : source.pathExtension
                let stem = ext.isEmpty ? source.lastPathComponent : source.deletingPathExtension().lastPathComponent
                let suffix = ext.isEmpty ? "" : "." + ext
                var destination = desktop.appendingPathComponent(source.lastPathComponent)
                var n = 2
                while fm.fileExists(atPath: destination.path) {
                    destination = desktop.appendingPathComponent("\(stem) \(n)\(suffix)")
                    n += 1
                }
                try fm.copyItem(at: source, to: destination)
                copied.append(destination)
            } catch {
                failures.append("\(source.lastPathComponent) · \(error.localizedDescription)")
            }
        }
        return (copied, failures)
    }
}
