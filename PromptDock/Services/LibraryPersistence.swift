import Foundation

struct LibraryLoadResult {
    var library: PromptLibrary
    var recoveryMessage: String?
}

enum LibraryPersistenceError: LocalizedError {
    case importTooLarge(Int64)
    case notARegularFile

    var errorDescription: String? {
        switch self {
        case .importTooLarge(let bytes):
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            return "导入文件过大（\(formatter.string(fromByteCount: bytes))），上限为 20 MB。"
        case .notARegularFile:
            return "所选项目不是可读取的 JSON 文件。"
        }
    }
}

final class LibraryPersistence {
    static let maximumImportBytes: Int64 = 20 * 1_024 * 1_024
    static let maximumBackupCount = 5

    let baseDirectory: URL
    let libraryURL: URL
    let backupsDirectory: URL

    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager

        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = applicationSupport.appendingPathComponent("PromptDock", isDirectory: true)
        }

        libraryURL = self.baseDirectory.appendingPathComponent("prompt-library.json", isDirectory: false)
        backupsDirectory = self.baseDirectory.appendingPathComponent("Backups", isDirectory: true)

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func loadOrCreate() throws -> LibraryLoadResult {
        try ensureDirectories()

        guard fileManager.fileExists(atPath: libraryURL.path) else {
            let library = PromptLibrary.starterLibrary()
            try save(library, creatingBackup: false)
            return LibraryLoadResult(library: library, recoveryMessage: nil)
        }

        do {
            let data = try Data(contentsOf: libraryURL, options: .mappedIfSafe)
            var library = try decoder.decode(PromptLibrary.self, from: data)
            library.normalize()
            try library.validate()
            return LibraryLoadResult(library: library, recoveryMessage: nil)
        } catch {
            let preservedURL = try preserveCorruptLibrary()
            let library = PromptLibrary.starterLibrary()
            try save(library, creatingBackup: false)
            return LibraryLoadResult(
                library: library,
                recoveryMessage: "原提示词库无法读取，已保留为 \(preservedURL.lastPathComponent)，并恢复初始示例。"
            )
        }
    }

    func save(_ input: PromptLibrary, creatingBackup: Bool = true) throws {
        try ensureDirectories()

        var library = input
        library.normalize()
        try library.validate()

        if creatingBackup, fileManager.fileExists(atPath: libraryURL.path) {
            _ = try backupCurrentLibrary(reason: "auto")
        }

        let data = try encoder.encode(library)
        try data.write(to: libraryURL, options: [.atomic])
        try pruneBackups()
    }

    @discardableResult
    func backupCurrentLibrary(reason: String) throws -> URL? {
        try ensureDirectories()
        guard fileManager.fileExists(atPath: libraryURL.path) else { return nil }

        let destination = backupsDirectory.appendingPathComponent(
            "prompt-library.\(sanitized(reason))-\(timestamp())-\(UUID().uuidString.prefix(8)).json"
        )
        try fileManager.copyItem(at: libraryURL, to: destination)
        try pruneBackups()
        return destination
    }

    func importLibrary(from sourceURL: URL) throws -> PromptLibrary {
        let values = try sourceURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey])
        guard values.isRegularFile == true else {
            throw LibraryPersistenceError.notARegularFile
        }

        let byteCount = Int64(values.fileSize ?? values.totalFileAllocatedSize ?? 0)
        guard byteCount <= Self.maximumImportBytes else {
            throw LibraryPersistenceError.importTooLarge(byteCount)
        }

        let data = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        guard Int64(data.count) <= Self.maximumImportBytes else {
            throw LibraryPersistenceError.importTooLarge(Int64(data.count))
        }

        var imported = try decoder.decode(PromptLibrary.self, from: data)
        imported.normalize()
        try imported.validate()

        _ = try backupCurrentLibrary(reason: "before-import")
        try save(imported, creatingBackup: false)
        return imported
    }

    func exportLibrary(_ input: PromptLibrary, to destinationURL: URL) throws {
        var library = input
        library.normalize()
        try library.validate()
        let data = try encoder.encode(library)
        try data.write(to: destinationURL, options: [.atomic])
    }

    private func ensureDirectories() throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
    }

    private func preserveCorruptLibrary() throws -> URL {
        let destination = baseDirectory.appendingPathComponent("prompt-library.corrupt-\(timestamp()).json")
        try fileManager.copyItem(at: libraryURL, to: destination)
        return destination
    }

    private func pruneBackups() throws {
        guard fileManager.fileExists(atPath: backupsDirectory.path) else { return }
        let urls = try fileManager.contentsOfDirectory(
            at: backupsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        let regularFiles = urls.filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        let sorted = regularFiles.sorted {
            let left = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return left > right
        }

        for url in sorted.dropFirst(Self.maximumBackupCount) {
            try fileManager.removeItem(at: url)
        }
    }

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return formatter.string(from: Date())
    }

    private func sanitized(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return value.unicodeScalars.map { allowed.contains($0) ? Character(String($0)) : "-" }.reduce(into: "") { $0.append($1) }
    }
}
