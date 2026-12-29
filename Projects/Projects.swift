import Foundation
import Darwin

struct Project: Codable, Equatable {
    let path: String
    let device: Int32
    let inode: UInt64

    init(_ url: URL) throws {
        let root = url.standardizedFileURL
        var info = stat()
        guard root.path != "/", root.path != NSHomeDirectory(),
              !root.path.hasPrefix("/System/"), root.path == root.resolvingSymlinksInPath().standardizedFileURL.path,
              lstat(root.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == getuid() else { throw ProjectError.invalid }
        var parent = root
        while parent.path != "/" && parent.path != NSHomeDirectory() {
            for name in [".codex/hooks.json", ".codex/config.toml"] {
                guard lstat(parent.appendingPathComponent(name).path, &info) != 0,
                      errno == ENOENT else { throw ProjectError.conflict }
            }
            if parent.path == "/" || parent.path == NSHomeDirectory() { break }
            parent.deleteLastPathComponent()
        }
        guard lstat(root.path, &info) == 0 else { throw ProjectError.invalid }
        path = root.path
        device = info.st_dev
        inode = info.st_ino
    }
}

enum ProjectError: Error { case invalid, conflict, unsafe }

struct ProjectStore {
    let directory: URL
    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/R53Esle-Projects")) {
        self.directory = directory
    }
    var file: URL { directory.appendingPathComponent("projects.json") }

    private func checkDirectory() throws {
        var st = stat()
        guard lstat(directory.path, &st) == 0, st.st_uid == getuid(),
              st.st_mode & S_IFMT == S_IFDIR, st.st_mode & 0o777 == 0o700
        else { throw ProjectError.unsafe }
    }

    func load() throws -> [Project] {
        var st = stat()
        if lstat(directory.path, &st) != 0 && errno == ENOENT { return [] }
        try checkDirectory()
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        if fd < 0 && errno == ENOENT { return [] }
        guard fd >= 0 else { throw ProjectError.unsafe }
        let stream = FileHandle(fileDescriptor:fd, closeOnDealloc:true)
        defer { stream.closeFile() }
        guard fstat(fd, &st) == 0, st.st_uid == getuid(), st.st_nlink == 1,
              st.st_mode & S_IFMT == S_IFREG, st.st_mode & 0o777 == 0o600,
              st.st_size <= 262144 else { throw ProjectError.unsafe }
        let list = try JSONDecoder().decode([Project].self, from:stream.readData(ofLength:262145))
        guard list.count <= 64, Set(list.map(\.path)).count == list.count else { throw ProjectError.unsafe }
        return list
    }

    func save(_ list: [Project]) throws {
        guard list.count <= 64, Set(list.map(\.path)).count == list.count else { throw ProjectError.invalid }
        if mkdir(directory.path, 0o700) != 0 && errno != EEXIST { throw ProjectError.unsafe }
        try checkDirectory()
        _ = try load()
        let temp = directory.appendingPathComponent(UUID().uuidString)
        let data = try JSONEncoder().encode(list)
        guard data.count <= 262144 else { throw ProjectError.invalid }
        let fd = open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw ProjectError.unsafe }
        defer { close(fd); unlink(temp.path) }
        let n = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
        guard n == data.count, fsync(fd) == 0, rename(temp.path,file.path) == 0 else { throw ProjectError.unsafe }
    }
}
