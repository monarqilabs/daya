import Foundation

/// Read-only Mac care. Measures folders with `du` off the main thread and suggests where to look.
/// Never deletes, moves or empties anything: the only action is opening a folder in Finder.
enum MacCare {
    static let candidates = ["Downloads", "Desktop", "Movies", "Documents", "Library/Caches"]

    /// Sizes in bytes of the user's usual big folders, largest first. Folders we cannot read are skipped.
    static func bigFolders() -> [(url: URL, bytes: Int64)] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return candidates.compactMap { c -> (URL, Int64)? in
            let u = home.appendingPathComponent(c)
            guard let kb = du(u) else { return nil }
            return (u, kb * 1024)
        }.sorted { $0.1 > $1.1 }
    }

    /// Trash size, or nil when macOS does not let us read it (no Full Disk Access): then we stay quiet.
    static func trashBytes() -> Int64? {
        let t = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        guard (try? FileManager.default.contentsOfDirectory(atPath: t.path)) != nil else { return nil }
        return du(t).map { $0 * 1024 }
    }

    private static func du(_ u: URL) -> Int64? {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/du"); p.arguments = ["-sk", u.path]
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        p.waitUntilExit()
        let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return s.split(separator: "\t").first.flatMap { Int64($0.trimmingCharacters(in: .whitespaces)) }
    }

    static func gb(_ b: Int64) -> String { String(format: "%.1f GB", Double(b) / 1e9) }

    /// Card listing the top folders; id carries the folder to open.
    static func folderCard(_ top: [(url: URL, bytes: Int64)]) -> Card? {
        guard let first = top.first else { return nil }
        let list = top.prefix(3).map { "\($0.url.lastPathComponent) \(gb($0.bytes))" }.joined(separator: " · ")
        return Card(id: "open:" + first.url.path, kind: .mac, title: L10n.t("care.big"), subtitle: list, actions: [.start, .skip], clip: "chubby")
    }

    static func trashCard(_ bytes: Int64) -> Card {
        let t = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        return Card(id: "open:" + t.path, kind: .mac, title: L10n.f("care.trash", gb(bytes)), subtitle: L10n.t("care.trash.sub"), actions: [.start, .skip], clip: "trash")
    }
}
