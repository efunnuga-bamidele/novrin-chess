import Foundation

public enum SafeFile {
    /// Writes beside the file, brings it to the disk, then swaps. The old file is whole until the new one is.
    public static func write(_ data: Data, to file: URL, isFlushed: Bool = true) throws {
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let new = folder.appendingPathComponent(".\(file.lastPathComponent).new")
        let f = open(new.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0o600)
        guard f >= 0 else { throw error() }
        do {
            let h = FileHandle(fileDescriptor: f, closeOnDealloc: false)
            defer { close(f) }
            try h.write(contentsOf: data)
            if isFlushed { guard fsync(f) == 0 else { throw error() } }
        } catch { unlink(new.path); throw error }
        guard rename(new.path, file.path) == 0 else { throw error() }
    }
    /// Gives the file a name that no other one has. Never overwrites. Nil when that is not possible.
    static func keep(_ url: URL, as word: String, isSecondName: Bool = false) -> String? {
        for n in 1...999 {
            let kept = "\(url.deletingPathExtension().lastPathComponent) \(word) \(n).json", to = url.deletingLastPathComponent().appendingPathComponent(kept).path
            if (isSecondName ? link(url.path, to) : renamex_np(url.path, to, UInt32(RENAME_EXCL))) == 0 { return kept }
            if errno != EEXIST { break }
        }
        return nil
    }
    static func error() -> NSError { NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
}

/// Why a saved file was not taken.
public enum Trouble: Equatable, Sendable {
    /// Renamed to this.
    case damaged(String)
    /// There were two that could be read. They were put together, and the older one is kept.
    case two
    case newer
    case unreadable(String)
}

private struct Head: Decodable { let version: Int }

/// All games, each in a file of its own.
public final class GameStore: @unchecked Sendable {
    public static let version = 1
    private struct Whole<G: Codable>: Codable { let version: Int, game: G }
    public let folder: URL
    /// Files that must not be written: they are of a newer version or could not be read.
    private let lock = NSLock()
    private var closed: Set<String> = []
    public init(folder: URL) { self.folder = folder }

    public func file(_ id: String) -> URL { folder.appendingPathComponent("\(id).json") }
    /// The numbers of all games that lie there. Throws when the folder is there but cannot be read.
    public func list() throws -> [String] {
        do { return try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.filter(Game.isID) } catch CocoaError.fileReadNoSuchFile { return [] }
    }
    public func load(_ id: String) -> (game: Game?, trouble: Trouble?) {
        let url = file(id)
        func close(_ t: Trouble) -> (Game?, Trouble?) { lock.withLock { _ = closed.insert(id) }; return (nil, t) }
        let data: Data
        do {
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 16 << 20 { return close(.unreadable("It is too large.")) }
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile { return (nil, nil) } catch { return close(.unreadable(error.localizedDescription)) }
        if let head = try? JSONDecoder().decode(Head.self, from: data) {
            if head.version > Self.version { return close(.newer) }
            if head.version == Self.version, var g = try? JSONDecoder().decode(Whole<Game>.self, from: data).game {
                // The name of the file counts, so a copy does not take the place of another
                if g.id != id { g.renew(id: id) }
                return (g, nil)
            }
        }
        if let kept = SafeFile.keep(url, as: "damaged") { return (nil, .damaged(kept)) }
        return close(.unreadable("It is damaged and cannot be renamed."))
    }
    public func save(_ g: Game, isFlushed: Bool = true) throws {
        if lock.withLock({ closed.contains(g.id) }) { throw CocoaError(.fileWriteNoPermission) }
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        try SafeFile.write(try e.encode(Whole(version: Self.version, game: g)), to: file(g.id), isFlushed: isFlushed)
    }
}

/// One saved file with a value. It never overwrites what it could not read: a damaged file is renamed, one of a newer version stays and gets a neighbour.
public final class Shelf<Value: Codable> {
    public static var version: Int { 1 }
    private struct Whole: Codable {
        let version: Int
        /// Which file beside this one is already in it. It is written together with the content, so nothing is ever put in twice.
        var joined: String?
        let content: Value
    }
    public let folder: URL, name: String
    /// Where this version saves. Nil: nothing can be saved safely.
    public private(set) var file: URL?
    /// Two files were put together, and that is not saved yet.
    public private(set) var isUnsaved = false
    private var joined: String?
    public init(folder: URL, name: String) { self.folder = folder; self.name = name }

    /// Reads the file, and decides where to save from now on. `join` puts two files together, the earlier one first.
    public func load(join: (Value, Value) -> Value = { $1 }) -> (value: Value?, troubles: [Trouble]) {
        let own = folder.appendingPathComponent("\(name).json"), beside = folder.appendingPathComponent("\(name) v\(Self.version).json")
        let first = read(own), second = read(beside)
        var troubles = [first.1, second.1].compactMap { $0 }
        // The first one stays as it is
        guard first.2 else { file = second.2 ? beside : nil; return (second.0, troubles) }
        file = own
        // Nothing beside it, as nearly always
        guard let extra = second.0 else { return (first.0, troubles) }
        // The first one can be used again, or is gone. What was saved beside it meanwhile moves to its place
        guard let main = first.0 else {
            if renamex_np(beside.path, own.path, UInt32(RENAME_EXCL)) != 0 { file = beside }
            return (extra, troubles)
        }
        let mark = Self.mark(beside)
        // Put together before; only the other file still lies there. It gets out of the way
        if let mark, mark == joined { _ = SafeFile.keep(beside, as: "older"); return (main, troubles) }
        let isOwnLater = Self.date(own) > Self.date(beside)
        // The first file will be written anew, so when it is the older one, it is kept under a second name. When that fails nothing is changed, and the next start tries again
        guard let mark, isOwnLater || SafeFile.keep(own, as: "older", isSecondName: true) != nil else { file = isOwnLater ? own : beside; return (isOwnLater ? main : extra, troubles) }
        joined = mark
        isUnsaved = true
        troubles.append(.two)
        return (isOwnLater ? join(extra, main) : join(main, extra), troubles)
    }
    /// Tells one content from another.
    private static func mark(_ url: URL) -> String? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return "\(d.count) \(String(d.reduce(0xCBF2_9CE4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }, radix: 16))"
    }
    private static func date(_ url: URL) -> Double {
        var info = stat()
        return lstat(url.path, &info) == 0 ? Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9 : 0
    }
    private func read(_ url: URL) -> (Value?, Trouble?, Bool) {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            return errno == ENOENT ? (nil, nil, true) : (nil, .unreadable(String(cString: strerror(errno))), false)
        }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { return (nil, .unreadable(error.localizedDescription), false) }
        if let head = try? JSONDecoder().decode(Head.self, from: data) {
            if head.version > Self.version { return (nil, .newer, false) }
            if head.version == Self.version, let whole = try? JSONDecoder().decode(Whole.self, from: data) {
                if url.lastPathComponent == "\(name).json" { joined = whole.joined }
                return (whole.content, nil, true)
            }
        }
        if let kept = SafeFile.keep(url, as: "damaged") { return (nil, .damaged(kept), true) }
        return (nil, .unreadable("It is damaged and cannot be renamed."), false)
    }
    public func save(_ value: Value) throws {
        guard let file else { throw CocoaError(.fileWriteNoPermission) }
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        try SafeFile.write(try e.encode(Whole(version: Self.version, joined: file.lastPathComponent == "\(name).json" ? joined : nil, content: value)), to: file)
        isUnsaved = false
    }
}

/// True for the first app that uses this folder, until it ends.
public final class Lock {
    private let file: Int32
    public init?(folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        file = open(folder.appendingPathComponent(".lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        // Without a lock file (a full or read-only disk) the app runs all the same
        if file >= 0, flock(file, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK { close(file); return nil }
    }
    deinit { if file >= 0 { close(file) } }
}
