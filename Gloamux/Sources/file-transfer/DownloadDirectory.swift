import Darwin
import Foundation

/// A directory selected on this Mac. All names below it are single components, opened relative
/// to a directory descriptor so a symbolic link cannot redirect a later write or cleanup.
public struct DownloadDirectory: Sendable, Equatable {
    private let handle: FileHandle
    public let url: URL
    private let device: dev_t
    private let inode: ino_t

    public init(opening url: URL) throws {
        try self.init(fd: open(url.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC), url: url)
    }

    private init(fd: Int32, url: URL) throws {
        guard fd >= 0 else { throw Self.systemError }
        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        self.url = url
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw Self.systemError }
        device = info.st_dev
        inode = info.st_ino
    }

    public static func ==(lhs: Self, rhs: Self) -> Bool {
        lhs.device == rhs.device && lhs.inode == rhs.inode
    }

    private static var systemError: POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    public static func validate(_ name: String) throws {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0)
        else { throw POSIXError(.EINVAL) }
    }

    public func subdirectory(_ name: String, create: Bool, permissions: mode_t = 0o755) throws -> Self {
        try Self.validate(name)
        if create, mkdirat(handle.fileDescriptor, name, permissions) != 0, errno != EEXIST {
            throw Self.systemError
        }
        let fd = openat(handle.fileDescriptor, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        return try Self(fd: fd, url: url.appendingPathComponent(name, isDirectory: true))
    }

    public func attributes(_ name: String) throws -> stat? {
        try Self.validate(name)
        var info = stat()
        if fstatat(handle.fileDescriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 {
            return info
        }
        if errno == ENOENT {
            return nil
        }
        throw Self.systemError
    }

    /// Create exclusively, or reopen a regular file for resuming. Never truncate during the open.
    public func openFile(_ name: String, existing: Bool) throws -> FileHandle {
        try Self.validate(name)
        let flags = O_WRONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK | (existing ? 0 : O_CREAT | O_EXCL)
        let fd = openat(handle.fileDescriptor, name, flags, 0o600)
        guard fd >= 0 else { throw Self.systemError }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw Self.systemError }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else { throw POSIXError(.EINVAL) }
        return file
    }

    public func commit(_ partial: String, to name: String, replacing: Bool) throws {
        try Self.validate(partial)
        try Self.validate(name)
        let fd = handle.fileDescriptor
        guard renameatx_np(fd, partial, fd, name, replacing ? 0 : UInt32(RENAME_EXCL)) == 0 else { throw Self.systemError }
    }

    public func removeFile(_ name: String) throws {
        try Self.validate(name)
        guard unlinkat(handle.fileDescriptor, name, 0) == 0 || errno == ENOENT else { throw Self.systemError }
    }
}
