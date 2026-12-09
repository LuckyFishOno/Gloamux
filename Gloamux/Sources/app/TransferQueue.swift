import FileTransfer
import Foundation
import os

/// What to do when a file already exists where a transfer would write it.
enum TransferConflictPolicy: Sendable {
    case replace
    case skip
}

enum TransferDirection: Sendable {
    case upload
    case download
}

/// One queued upload or download: a file, or a folder copied with everything inside it.
@MainActor
final class TransferItem: ObservableObject, Identifiable {
    enum State: Equatable {
        case waiting
        case running
        case done
        case skipped
        case cancelled
        /// The connection broke; the next attempt starts in this many seconds.
        case retrying(Int)
        case failed(String)
        var isFinished: Bool {
            switch self {
            case .waiting,
                 .running,
                 .retrying: return false
            default: return true
            }
        }
    }

    /// A file copied under a temporary name that an interrupted attempt left, so the next attempt can continue it.
    struct Partial: Equatable {
        /// The temporary copy: a Mac path for a download, a remote path for an upload.
        let path: String
        /// The source's size and modification time when the copy began. A retry continues only an unchanged source.
        let size: UInt64?
        let modified: Date?
        var directory: DownloadDirectory?
    }

    let id = UUID()
    let direction: TransferDirection
    let name: String
    /// Local file path for an upload, remote path for a download.
    let source: String
    /// Folder the item is copied into: remote for an upload, local for a download.
    let destinationFolder: String
    let isFolder: Bool
    let host: String
    let route: [ConnectionEndpoint]?
    let policy: TransferConflictPolicy
    /// The name a single file is copied to, when it is not its own.
    let newName: String?
    weak var tab: SessionTab?
    @Published var state: State = .waiting
    @Published var bytes: UInt64 = 0
    @Published var total: UInt64?
    @Published var filesDone = 0
    @Published var fileCount = 0
    /// The size known when it was queued, such as a listed file's size, until the transfer measures `total` itself.
    let expectedSize: UInt64?
    /// Partial copies by destination path, kept after a failure so a retry continues them.
    var partials: [String: Partial] = [:]
    /// Destinations an earlier attempt finished; a retried folder skips them.
    struct CompletedFile: Equatable {
        let size: UInt64?
        let modified: Date?
    }

    var completed: [String: CompletedFile] = [:]
    /// Attempts made so far, counting retries after a broken connection.
    var attempts = 0
    /// The last attempt ended with a broken connection, so its partial copies are kept for "Try again".
    var interrupted = false
    /// Names the temporary copies of this item, so a retry finds them again.
    var tag: String {
        String(id.uuidString.prefix(8)).lowercased()
    }

    init(
        direction: TransferDirection,
        name: String,
        source: String,
        destinationFolder: String,
        isFolder: Bool,
        tab: SessionTab,
        policy: TransferConflictPolicy,
        expectedSize: UInt64? = nil,
        newName: String? = nil
    ) {
        self.newName = newName
        self.direction = direction
        self.name = name
        self.source = source
        self.destinationFolder = destinationFolder
        self.isFolder = isFolder
        self.tab = tab
        self.route = tab.transferRoute
        self.host = tab.transferRoute?.last?.host ?? tab.host
        self.policy = policy
        self.expectedSize = expectedSize
    }

    // Paths are components so that a folder conflicts with its children but not a similarly named sibling.
    private lazy var localComponents: [String] = {
        let path = direction == .upload ? source : destinationPath
        return URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().pathComponents.map { $0.lowercased() }
    }()

    private lazy var remoteComponents: [String] = {
        let path = direction == .download ? source : destinationPath
        // Relative paths are compared conservatively when they contain a parent step.
        return (path as NSString).pathComponents.filter { $0 != "." }.map { $0.lowercased() }
    }()

    private var destinationPath: String {
        let component = isFolder ? (source as NSString).lastPathComponent : newName ?? name
        if component == "/" || component == "." {
            return destinationFolder
        }
        return (destinationFolder as NSString).appendingPathComponent(component)
    }

    func overlapsWrites(of other: TransferItem) -> Bool {
        if direction == .download || other.direction == .download {
            if localComponents.starts(with: other.localComponents) || other.localComponents.starts(with: localComponents) {
                return true
            }
        }
        guard host.lowercased() == other.host.lowercased(), direction == .upload || other.direction == .upload else {
            return false
        }
        if
            remoteComponents.contains("..") || other.remoteComponents.contains("..") ||
            (remoteComponents.first == "/") != (other.remoteComponents.first == "/")
        {
            return true
        }
        return remoteComponents.starts(with: other.remoteComponents) || other.remoteComponents.starts(with: remoteComponents)
    }

    /// When it began moving bytes and when it ended, for its speed and for how long it stays in the sidebar.
    var started: Date?
    @Published var finished: Date?

    /// Bytes this item will move, as far as is known yet.
    var size: UInt64? {
        total ?? expectedSize
    }

    var fraction: Double? {
        guard let total, total > 0 else { return state == .done ? 1 : nil }
        return min(1, Double(bytes) / Double(total))
    }
}

/// Tune the number of active items using aggregate payload throughput. Separate thresholds
/// for increasing and decreasing the limit keep it stable near a boundary.
struct TransferConcurrency {
    private(set) var limit = 2
    private var slowSamples = 0

    mutating func sample(bytesPerSecond: Double, active: Int, waiting: Bool) {
        let mebibyte = 1_048_576.0
        if active >= limit, waiting, bytesPerSecond >= Double(limit) * 2 * mebibyte {
            limit = min(5, limit + 1)
            slowSamples = 0
        } else if limit > 2, bytesPerSecond < Double(limit - 1) * mebibyte {
            slowSamples += 1
            if slowSamples == 2 {
                limit -= 1
                slowSamples = 0
            }
        } else {
            slowSamples = 0
        }
    }
}

/// Schedules independent transfers across the windows and panels that share this queue.
///
/// Files are written beside their destination under a temporary name and moved into place only when complete, so
/// a failed or cancelled transfer leaves an existing file as it was.
@MainActor
final class TransferQueue: ObservableObject {
    @Published private(set) var items: [TransferItem] = []
    /// Bumped after each item ends, so file lists can refresh the folders it changed.
    @Published private(set) var revision = 0
    private weak var model: WorkspaceModel?
    private var active: [UUID: Task<Void, Never>] = [:]
    private var startsSinceOldest = 0
    private var concurrency = TransferConcurrency()
    private var sampler: Task<Void, Never>?
    private var sampledBytes: UInt64 = 0

    init(model: WorkspaceModel? = nil) {
        self.model = model
    }

    func attach(_ model: WorkspaceModel) {
        self.model = model
    }

    var isActive: Bool {
        items.contains { !$0.state.isFinished }
    }

    func hasPendingTransfers(for tab: SessionTab) -> Bool {
        items.contains { $0.tab === tab && !$0.state.isFinished }
    }

    // MARK: Queueing

    func upload(_ urls: [URL], to remoteFolder: String, via tab: SessionTab, policy: TransferConflictPolicy) {
        let batch = urls.map { url in
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            return TransferItem(
                direction: .upload,
                name: url.lastPathComponent,
                source: url.path,
                destinationFolder: remoteFolder,
                isFolder: isFolder,
                tab: tab,
                policy: policy,
                expectedSize: isFolder
                    ? nil
                    : Self.localSize(url.path)
            )
        }
        items.append(contentsOf: batch)
        start()
    }

    /// `sizes` holds the listed size of files, keyed by remote path, so progress has a total before each one starts.
    func download(
        _ entries: [(path: String, isDirectory: Bool)],
        to localFolder: URL,
        via tab: SessionTab,
        policy: TransferConflictPolicy,
        sizes: [String: UInt64] = [:]
    ) {
        let batch = entries.map { entry in
            return TransferItem(
                direction: .download,
                name: (entry.path as NSString).lastPathComponent,
                source: entry.path,
                destinationFolder: localFolder.path,
                isFolder: entry.isDirectory,
                tab: tab,
                policy: policy,
                expectedSize: entry.isDirectory ? nil : sizes[entry.path]
            )
        }
        items.append(contentsOf: batch)
        start()
    }

    /// Queues one copy, such as a line of an sftp command.
    func add(_ item: TransferItem) {
        items.append(item)
        start()
    }

    /// Names among `names` that already exist in the remote folder, so the caller can ask before queueing.
    func remoteConflicts(_ names: [String], in folder: String, via tab: SessionTab) async -> [String] {
        guard
            let model, let transfer = try? await model.sftp(for: tab),
            let existing = try? await transfer.listDirectory(folder)
        else { return [] }
        let taken = Set(existing.map(\.name))
        return names.filter { taken.contains($0) }
    }

    nonisolated static func localConflicts(_ names: [String], in folder: URL) -> [String] {
        names.filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    func cancel(_ item: TransferItem) {
        if let task = active[item.id] {
            task.cancel()
        } else if item.state == .waiting {
            item.completed.removeAll()
            item.state = .cancelled
            item.finished = Date()
        }
    }

    func cancelAll() {
        for item in items where item.state == .waiting { cancel(item) }
        for task in active.values { task.cancel() }
    }

    /// Puts a failed item back in the queue. Files it finished are not copied again, and partial copies continue
    /// where the server allows it.
    func retry(_ item: TransferItem) {
        guard case .failed = item.state else { return }
        item.state = .waiting
        item.finished = nil
        start()
    }

    /// Tells file lists that something on a server changed outside the queue, such as an uploaded edit.
    func noteChange() {
        revision += 1
    }

    func clearFinished() {
        for item in items where item.state.isFinished { discardPartials(item) }
        items.removeAll { $0.state.isFinished }
    }

    /// Removes the temporary copies an item left, on this Mac and, when the session is still connected, on the server.
    private func discardPartials(_ item: TransferItem) {
        let partials = Array(item.partials.values)
        item.partials = [:]
        guard !partials.isEmpty else { return }
        if item.direction == .download {
            for partial in partials {
                try? partial.directory?.removeFile((partial.path as NSString).lastPathComponent)
            }
            return
        }
        guard let model, let tab = item.tab else { return }
        Task {
            guard let transfer = try? await self.fileSystem(for: item, tab: tab, model: model) else { return }
            for partial in partials { try? await transfer.removeFile(partial.path) }
        }
    }

    // MARK: Running

    private func start() {
        while active.count < concurrency.limit, let item = nextItem() {
            item.started = Date()
            item.state = .running
            active[item.id] = Task { await self.run(item) }
        }
        if active.isEmpty {
            sampler?.cancel()
            sampler = nil
            sampledBytes = 0
            concurrency = TransferConcurrency()
            startsSinceOldest = 0
        } else if sampler == nil {
            sampler = Task { @MainActor [weak self] in
                var previous = ProcessInfo.processInfo.systemUptime
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled, let self else { return }
                    let now = ProcessInfo.processInfo.systemUptime
                    let elapsed = now - previous
                    previous = now
                    guard elapsed > 0 else { continue }
                    self.concurrency.sample(
                        bytesPerSecond: Double(self.sampledBytes) / elapsed,
                        active: self.active.count,
                        waiting: self.items.contains { $0.state == .waiting }
                    )
                    self.sampledBytes = 0
                    self.start()
                }
            }
        }
    }

    /// Protocol progress includes the resumed prefix. Count only new payload for this file and attempt.
    private func progress(
        for item: TransferItem,
        base: UInt64,
        offset: UInt64
    ) -> (report: ProgressHandler, flush: @MainActor () -> Void) {
        let sample = OSAllocatedUnfairLock(initialState: (bytes: offset, next: ContinuousClock.now))
        var last = offset
        let attempt = item.attempts
        let record: @MainActor (UInt64) -> Void = { bytes in
            guard bytes > last, item.attempts == attempt, item.state == .running else { return }
            self.sampledBytes += bytes - last
            last = bytes
            item.bytes = max(item.bytes, base + bytes)
        }
        let report: ProgressHandler = { progress in
            let publish = sample.withLock { sample in
                sample.bytes = max(sample.bytes, progress.bytesTransferred)
                let now = ContinuousClock.now
                guard now >= sample.next else { return false }
                sample.next = now + .milliseconds(100)
                return true
            }
            if publish {
                Task { @MainActor in record(sample.withLock { $0.bytes }) }
            }
        }
        return (report, { record(sample.withLock { $0.bytes }) })
    }

    private func nextItem() -> TransferItem? {
        let unfinished = items.filter { !$0.state.isFinished }
        let running = unfinished.filter { active[$0.id] != nil }
        let oldestFirst = startsSinceOldest >= 7
        var candidates = unfinished.indices.filter { unfinished[$0].state == .waiting }
        if !oldestFirst {
            candidates.sort {
                let left = unfinished[$0].size ?? .max, right = unfinished[$1].size ?? .max
                return left == right ? $0 < $1 : left < right
            }
        }
        // Check dependencies only until the first eligible candidate in scheduling order.
        for index in candidates {
            let item = unfinished[index]
            guard
                !running.contains(where: {
                    item.overlapsWrites(of: $0) || (item.tab?.ftpSecurity != nil && item.tab === $0.tab)
                }), !unfinished[..<index].contains(where: {
                    $0.state == .waiting && item.overlapsWrites(of: $0)
                })
            else { continue }
            startsSinceOldest = oldestFirst ? 0 : startsSinceOldest + 1
            return item
        }
        return nil
    }

    private func run(_ item: TransferItem) async {
        let record = item.tab?.historyID
        do {
            try Task.checkCancellation()
            try await attempt(item)
            if item.state == .running {
                item.state = .done
            }
        } catch is CancellationError {
            item.state = .cancelled
            discardPartials(item)
        } catch {
            item.state = .failed(message(for: error, fallback: "File transfer failed."))
            // A refused copy has nothing worth continuing; an interrupted one keeps its bytes for "Try again".
            if !item.interrupted, item.route == item.tab?.transferRoute {
                discardPartials(item)
            }
        }
        if item.state == .done || item.state == .cancelled || item.state == .skipped {
            item.completed.removeAll()
        }
        active[item.id] = nil
        item.finished = Date()
        note(item, in: record)
        revision += 1
        start()
    }

    private func note(_ item: TransferItem, in record: UUID?) {
        let path = item.direction == .download ? item.source : Self.remoteChild(item.destinationFolder, item.newName ?? item.name)
        switch item.state {
        case .done: model?.history.add(
                item.direction == .download ? .downloaded : .uploaded,
                to: record,
                detail: path,
                bytes: item.bytes
            )
        case .skipped: model?.history.add(.skipped, to: record, detail: path)
        case .failed(let reason): model?.history.add(.transferFailed, to: record, detail: path + ": " + reason)
        default: break
        }
    }

    /// Seconds to wait before each new attempt after the connection breaks.
    static var retryDelays: [UInt64] = [2, 5, 10]

    /// Runs the item, trying again after a broken connection. A copy the server refused is not tried again.
    private func attempt(_ item: TransferItem) async throws {
        var tries = 0
        while true {
            try Task.checkCancellation()
            item.attempts += 1
            var connection: (any RemoteFileSystem)?
            do {
                guard let model, let tab = item.tab else { throw WorkspaceError.disconnected }
                let transfer = try await fileSystem(for: item, tab: tab, model: model)
                connection = transfer
                try await perform(item, using: transfer)
                return
            } catch {
                try Task.checkCancellation()
                item.interrupted = retries(after: error, item, using: connection)
                guard tries < Self.retryDelays.count, item.interrupted else { throw error }
                let delay = Self.retryDelays[tries]
                tries += 1
                item.state = .retrying(Int(delay))
                try await Task.sleep(nanoseconds: delay * 1_000_000_000)
                item.state = .running
            }
        }
    }

    /// Whether `error` came from a broken connection rather than from the server or this Mac refusing the copy. A
    /// session the user disconnected is not waited for; one that lost its connection may reconnect in time.
    private func retries(after error: Error, _ item: TransferItem, using connection: (any RemoteFileSystem)?) -> Bool {
        guard let tab = item.tab else { return false }
        if !tab.connected {
            return tab.transportLost
        }
        switch error {
        case is CancellationError,
             TransferError.localFileError,
             is WorkspaceError: return false
        case let FTPError.reply(code, _) where (400..<500).contains(code): return true
        default:
            // A refusal leaves the connection working; a dropped connection does not.
            return (connection ?? tab.transfer)?.isOpen == false
        }
    }

    private func fileSystem(for item: TransferItem, tab: SessionTab, model: WorkspaceModel) async throws -> any RemoteFileSystem {
        guard tab.connected else { throw WorkspaceError.disconnected }
        let changed = WorkspaceError.invalid("The transfer belongs to a different connection.")
        guard let route = item.route, route == tab.transferRoute else { throw changed }
        if let security = tab.ftpSecurity, tab.transfer?.isOpen == false {
            guard
                let port = Int(tab.port), route == [ConnectionEndpoint(tab.ftpTarget(
                    host: tab.host,
                    port: port,
                    security: security
                ))]
            else { throw changed }
        }
        let transfer = try await model.sftp(for: tab)
        guard route == tab.transferRoute, tab.transfer === transfer else { throw changed }
        return transfer
    }

    private func perform(_ item: TransferItem, using transfer: any RemoteFileSystem) async throws {
        switch (item.direction, item.isFolder) {
        case (.upload, false):
            item.fileCount = 1
            item.total = Self.localSize(item.source)
            let skipped = try await uploadFile(
                URL(fileURLWithPath: item.source),
                into: item.destinationFolder,
                transfer,
                item,
                base: 0
            )
            if skipped {
                item.state = .skipped
            }
            item.filesDone = 1
        case (.upload, true):
            try await uploadFolder(URL(fileURLWithPath: item.source), into: item.destinationFolder, transfer, item)
        case (.download, false):
            item.fileCount = 1
            let entry = try await transfer.entry(at: item.source)
            item.total = entry?.size
            let skipped = try await downloadFile(
                item.source,
                entry: entry,
                into: DownloadDirectory(opening: URL(fileURLWithPath: item.destinationFolder)),
                transfer,
                item,
                base: 0
            )
            if skipped {
                item.state = .skipped
            }
            item.filesDone = 1
        case (.download, true):
            try await downloadFolder(item.source, into: URL(fileURLWithPath: item.destinationFolder), transfer, item)
        }
    }

    nonisolated static func localSize(_ path: String) -> UInt64? {
        (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.uint64Value
    }

    private static func remoteChild(_ folder: String, _ name: String) -> String {
        folder == "/" ? "/" + name : (folder as NSString).appendingPathComponent(name)
    }

    /// Uploads one file into `folder`. Returns true when it was skipped because the name was taken.
    private func uploadFile(
        _ url: URL,
        into folder: String,
        _ transfer: any RemoteFileSystem,
        _ item: TransferItem,
        base: UInt64
    ) async throws -> Bool {
        let destination = Self.remoteChild(folder, item.isFolder ? url.lastPathComponent : item.newName ?? url.lastPathComponent)
        let existing = try await transfer.entry(at: destination)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let stamp = TransferItem.CompletedFile(size: values.fileSize.map(UInt64.init), modified: values.contentModificationDate)
        if item.completed[destination] == stamp, let size = stamp.size, existing?.isDirectory == false, existing?.size == size {
            return false
        }
        if existing != nil, item.policy == .skip {
            return true
        }
        if
            existing?
                .isDirectory == true
        {
            throw WorkspaceError.invalid("A folder named \(url.lastPathComponent) is already there.")
        }
        let partial = Self.remoteChild(folder, ".\(url.lastPathComponent).gloamux-\(item.tag).partial")
        let source = TransferItem.Partial(
            path: partial,
            size: stamp.size,
            modified: stamp.modified
        )
        var offset: UInt64 = 0
        // An earlier attempt of this item left part of the file; continue it when the Mac file is unchanged.
        if
            item.partials[destination] == source, await transfer.canResume(), let size = source.size,
            let sent = try? await transfer.entry(at: partial)?.size, sent <= size
        {
            offset = sent
        }
        item.partials[destination] = source
        let updates = progress(for: item, base: base, offset: offset)
        defer { updates.flush() }
        do {
            try await transfer.resumeUpload(
                localURL: url,
                to: partial,
                offset: offset,
                progress: updates.report
            )
            try Task.checkCancellation()
            try await transfer.commitUpload(partial, to: destination, replacing: existing != nil)
            item.partials[destination] = nil
            item.completed[destination] = stamp
        } catch is CancellationError {
            item.partials[destination] = nil
            try? await transfer.removeFile(partial)
            throw CancellationError()
        }
        return false
    }

    private func uploadFolder(
        _ root: URL,
        into folder: String,
        _ transfer: any RemoteFileSystem,
        _ item: TransferItem
    ) async throws {
        // Everything is listed first, so the progress bar knows the total before the first byte moves.
        let plan = try await Task.detached { try Self.localPlan(root) }.value
        item.fileCount = plan.files.count
        item.total = plan.files.reduce(0) { $0 + $1.size }
        let top = Self.remoteChild(folder, root.lastPathComponent)
        try await makeRemoteFolder(top, transfer)
        for relative in plan.folders { try await makeRemoteFolder(Self.remoteChild(top, relative), transfer) }
        var sent: UInt64 = 0
        item.filesDone = 0
        for file in plan.files.sorted(by: { $0.size < $1.size }) {
            try Task.checkCancellation()
            let parent = (file.relative as NSString).deletingLastPathComponent
            _ = try await uploadFile(
                root.appendingPathComponent(file.relative),
                into: parent.isEmpty
                    ? top
                    : Self.remoteChild(top, parent),
                transfer,
                item,
                base: sent
            )
            sent += file.size
            item.bytes = sent
            item.filesDone += 1
        }
    }

    private func makeRemoteFolder(_ path: String, _ transfer: any RemoteFileSystem) async throws {
        if let existing = try await transfer.entry(at: path) {
            guard existing.isDirectory
            else { throw WorkspaceError.invalid("\((path as NSString).lastPathComponent) exists and is not a folder.") }
            return
        }
        try await transfer.makeDirectory(path)
    }

    nonisolated private static func localPlan(_ root: URL) throws -> (folders: [String], files: [(
        relative: String,
        size: UInt64
    )]) {
        var folders: [String] = [], files: [(String, UInt64)] = []
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else {
            throw TransferError.localFileError("cannot read \(root.path)")
        }
        let base = root.standardizedFileURL.path
        for case let url as URL in walker {
            let values = try url.resourceValues(forKeys: Set(keys))
            let relative = String(url.standardizedFileURL.path.dropFirst(base.count + 1))
            if values.isSymbolicLink == true {
                continue
            }
            if values.isDirectory == true {
                folders.append(relative)
            } else {
                files.append((relative, UInt64(values.fileSize ?? 0)))
            }
        }
        return (folders, files)
    }

    /// Downloads one remote file into `folder`. Returns true when it was skipped because the name was taken.
    private func downloadFile(
        _ path: String,
        entry: RemoteEntry?,
        into folder: DownloadDirectory,
        _ transfer: any RemoteFileSystem,
        _ item: TransferItem,
        base: UInt64
    ) async throws -> Bool {
        let name = item.isFolder ? (path as NSString).lastPathComponent : item.newName ?? (path as NSString).lastPathComponent
        try DownloadDirectory.validate(name)
        let destination = folder.url.appendingPathComponent(name)
        let existing = try folder.attributes(name)
        let stamp = TransferItem.CompletedFile(size: entry?.size, modified: entry?.modified)
        if
            item.completed[destination.path] == stamp, let size = stamp.size, let existing,
            existing.st_mode & S_IFMT == S_IFREG, existing.st_size == size
        {
            return false
        }
        if existing != nil, item.policy == .skip {
            return true
        }
        if let existing, existing.st_mode & S_IFMT != S_IFREG {
            throw POSIXError(.EINVAL)
        }
        let partial = ".\(name).gloamux-\(item.tag).partial"
        let source = TransferItem.Partial(
            path: folder.url.appendingPathComponent(partial).path,
            size: entry?.size,
            modified: entry?.modified,
            directory: folder
        )
        let previous = item.partials[destination.path]
        let canContinue = previous == source && (source.size != nil || source.modified != nil)
        let file: FileHandle
        var offset: UInt64 = 0
        if
            canContinue, await transfer.canResume(), let info = try folder.attributes(partial),
            info.st_mode & S_IFMT == S_IFREG, UInt64(info.st_size) <= source.size ?? .max
        {
            file = try folder.openFile(partial, existing: true)
            offset = try file.seekToEnd()
            guard offset <= source.size ?? .max else { throw POSIXError(.EINVAL) }
        } else {
            if let previous {
                try previous.directory?.removeFile((previous.path as NSString).lastPathComponent)
            }
            file = try folder.openFile(partial, existing: false)
        }
        defer { try? file.close() }
        item.partials[destination.path] = source
        let updates = progress(for: item, base: base, offset: offset)
        defer { updates.flush() }
        do {
            try await transfer.resumeDownload(
                remotePath: path,
                to: file,
                offset: offset,
                progress: updates.report
            )
            try Task.checkCancellation()
            try folder.commit(partial, to: name, replacing: existing != nil)
            item.partials[destination.path] = nil
            item.completed[destination.path] = stamp
        } catch is CancellationError {
            item.partials[destination.path] = nil
            try? folder.removeFile(partial)
            throw CancellationError()
        }
        return false
    }

    private func downloadFolder(
        _ path: String,
        into folder: URL,
        _ transfer: any RemoteFileSystem,
        _ item: TransferItem
    ) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let root = try DownloadDirectory(opening: folder)
        let name = (path as NSString).lastPathComponent
        let top = (name == "/" || name == ".") ? [] : [name]
        var pending = [(path, top)]
        var files: [(path: String, entry: RemoteEntry, parents: [String])] = []
        func directory(_ components: [String], create: Bool) throws -> DownloadDirectory {
            try components.reduce(root) { try $0.subdirectory($1, create: create) }
        }
        while let (remote, parents) = pending.popLast() {
            try Task.checkCancellation()
            _ = try directory(parents, create: true)
            for entry in try await transfer.listDirectory(remote) {
                try DownloadDirectory.validate(entry.name)
                let child = Self.remoteChild(remote, entry.name)
                if entry.isDirectory {
                    pending.append((child, parents + [entry.name]))
                } else {
                    files.append((child, entry, parents))
                }
            }
        }
        item.fileCount = files.count
        item.total = files.reduce(0) { $0 + ($1.entry.size ?? 0) }
        item.filesDone = 0
        var received: UInt64 = 0
        for file in files.sorted(by: { ($0.entry.size ?? .max) < ($1.entry.size ?? .max) }) {
            try Task.checkCancellation()
            _ = try await downloadFile(
                file.path,
                entry: file.entry,
                into: directory(file.parents, create: false),
                transfer,
                item,
                base: received
            )
            received += file.entry.size ?? 0
            item.bytes = received
            item.filesDone += 1
        }
    }
}
