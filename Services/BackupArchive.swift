import CryptoKit
import SwiftData
import Foundation

/// Файл резервной копии для «Файлов» (`.formabackup`): база SwiftData и фото одним файлом.
///
/// Устройство файла (версия формата 1):
/// 1. 8 байт — метка `FORMABK1`;
/// 2. 4 байта — длина описания (big-endian);
/// 3. описание (JSON, `Manifest`): формат, версия формата и схемы, список файлов с размером и SHA-256;
/// 4. содержимое файлов подряд, в порядке описания. После них ничего быть не должно.
///
/// Чтение (`unpack`) ничему в файле не доверяет: проверяет метку, версии, каждый путь
/// (только файлы базы и папка внешних данных, без `..`, абсолютных путей и повторов),
/// точный размер и SHA-256 каждого файла. Распаковка идёт во временную папку,
/// которая переименовывается в итоговую только после всех проверок.
enum BackupArchive {
    static let fileExtension = "formabackup"
    static let format = "forma-backup"
    static let formatVersion = 1
    static let magic = Data("FORMABK1".utf8)

    /// Пределы против испорченных и чужих файлов.
    static let maxManifestSize = 8 * 1024 * 1024
    static let maxFileCount = 100_000
    static let maxPathLength = 1024
    /// Общий объём файлов в копии. Больше — это не копия приложения (и не поместится на iPhone).
    static let maxTotalSize: Int64 = 20 * 1024 * 1024 * 1024

    struct Entry: Codable, Equatable {
        /// Путь относительно папки копии, через «/».
        var path: String
        var size: Int64
        /// SHA-256 содержимого, hex.
        var sha256: String
    }

    struct Manifest: Codable, Equatable {
        var format: String
        var formatVersion: Int
        /// Версия схемы SwiftData, например «1.0.0».
        var schemaVersion: String
        var storeName: String
        var createdAt: Date
        var appVersion: String?
        var files: [Entry]
    }

    enum Failure: Error, Equatable {
        /// Это не файл резервной копии приложения.
        case notBackupFile
        /// Копия сделана более новой версией формата.
        case unsupportedFormat(Int)
        /// Копия другой версии схемы данных.
        case unsupportedSchema(String)
        /// Описание повреждено или нарушает правила (пути, повторы, размеры).
        case invalidManifest(String)
        /// Файл обрезан или после данных есть лишнее.
        case sizeMismatch
        /// Содержимое файла не совпало с контрольной суммой.
        case checksumMismatch(String)
        /// Папка назначения уже существует.
        case destinationExists
    }

    /// Текущая версия схемы в виде строки.
    static var currentSchemaVersion: String { versionString(AppSchema.Current.versionIdentifier) }

    /// Версии схемы, архивы которых можно импортировать: все из плана миграций.
    /// Архив старой версии после импорта переносится в текущую при открытии.
    static var supportedSchemaVersions: Set<String> {
        Set(AppMigrationPlan.schemas.map { versionString($0.versionIdentifier) })
    }

    private static func versionString(_ version: Schema.Version) -> String {
        "\(version.major).\(version.minor).\(version.patch)"
    }

    // MARK: - Запись

    /// Упаковывает папку копии (`storeName`, `-wal`, `-shm`, `.<имя>_SUPPORT/…`) в один файл.
    /// Посторонние файлы папки (например, отметка «Проверена») не попадают в архив.
    static func write(
        folder: URL,
        storeName: String = StoreBackup.defaultStoreName,
        to destination: URL,
        now: Date = .now,
        fileManager: FileManager = .default
    ) throws {
        var entries: [Entry] = []
        var sources: [URL] = []
        for (path, url) in try collectFiles(in: folder, storeName: storeName, fileManager: fileManager) {
            let (size, hash) = try digest(of: url)
            entries.append(Entry(path: path, size: size, sha256: hash))
            sources.append(url)
        }
        let manifest = Manifest(
            format: format,
            formatVersion: formatVersion,
            schemaVersion: currentSchemaVersion,
            storeName: storeName,
            createdAt: now,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            files: entries
        )
        // Тот же контроль, что при чтении: архив, который мы сами не прочли бы, не создаём.
        try validate(manifest)
        let manifestData = try encoder().encode(manifest)

        try? fileManager.removeItem(at: destination)
        guard fileManager.createFile(atPath: destination.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            try output.write(contentsOf: magic)
            let length = UInt32(manifestData.count).bigEndian
            try output.write(contentsOf: withUnsafeBytes(of: length) { Data($0) })
            try output.write(contentsOf: manifestData)
            for (entry, source) in zip(entries, sources) {
                let input = try FileHandle(forReadingFrom: source)
                defer { try? input.close() }
                // Второй проход сверяется с первым: если файл изменился между ними, архив не создаётся.
                var hasher = SHA256()
                var remaining = entry.size
                while remaining > 0 {
                    guard let chunk = try input.read(upToCount: Int(min(remaining, chunkSize))), !chunk.isEmpty else {
                        throw Failure.sizeMismatch   // файл изменился во время упаковки
                    }
                    hasher.update(data: chunk)
                    try output.write(contentsOf: chunk)
                    remaining -= Int64(chunk.count)
                }
                if let extra = try input.read(upToCount: 1), !extra.isEmpty { throw Failure.sizeMismatch }
                guard hex(hasher.finalize()) == entry.sha256 else { throw Failure.checksumMismatch(entry.path) }
            }
            try output.synchronize()
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    // MARK: - Чтение

    /// Читает и проверяет только описание (без распаковки).
    static func readManifest(of archive: URL) throws -> Manifest {
        try readHeader(of: archive).manifest
    }

    /// Описание и отпечаток содержимого: SHA-256 байтов описания. Описание перечисляет SHA-256
    /// каждого файла, поэтому разные по содержимому копии имеют разные отпечатки, даже с одной датой.
    static func readHeader(of archive: URL) throws -> (manifest: Manifest, contentID: String) {
        let input = try FileHandle(forReadingFrom: archive)
        defer { try? input.close() }
        var raw = Data()
        let manifest = try readManifest(from: input, archiveSize: try size(of: archive), raw: &raw)
        return (manifest, hex(SHA256.hash(data: raw)))
    }

    /// Полностью проверяет файл и распаковывает его в новую папку `destination`.
    /// При любой ошибке папка не создаётся (временная удаляется).
    @discardableResult
    static func unpack(_ archive: URL, to destination: URL, fileManager: FileManager = .default) throws -> Manifest {
        guard !fileManager.fileExists(atPath: destination.path) else { throw Failure.destinationExists }
        let input = try FileHandle(forReadingFrom: archive)
        defer { try? input.close() }
        let manifest = try readManifest(from: input, archiveSize: try size(of: archive))

        let parent = destination.deletingLastPathComponent()
        let temporary = parent.appendingPathComponent(".unpack-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
        do {
            let root = temporary.standardizedFileURL.path + "/"
            for entry in manifest.files {
                let target = temporary.appendingPathComponent(entry.path).standardizedFileURL
                // Повторная проверка уже по готовому пути: он обязан остаться внутри папки.
                guard target.path.hasPrefix(root) else { throw Failure.invalidManifest("path escapes: \(entry.path)") }
                try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard fileManager.createFile(atPath: target.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
                let output = try FileHandle(forWritingTo: target)
                defer { try? output.close() }
                var hasher = SHA256()
                var remaining = entry.size
                while remaining > 0 {
                    guard let chunk = try input.read(upToCount: Int(min(remaining, chunkSize))), !chunk.isEmpty else {
                        throw Failure.sizeMismatch
                    }
                    hasher.update(data: chunk)
                    try output.write(contentsOf: chunk)
                    remaining -= Int64(chunk.count)
                }
                guard hex(hasher.finalize()) == entry.sha256 else { throw Failure.checksumMismatch(entry.path) }
            }
            // После последнего файла данных быть не должно.
            if let extra = try input.read(upToCount: 1), !extra.isEmpty { throw Failure.sizeMismatch }
            try fileManager.moveItem(at: temporary, to: destination)
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
        return manifest
    }

    /// Полная проверка файла без распаковки: описание, размеры и SHA-256 каждого файла.
    @discardableResult
    static func verify(_ archive: URL) throws -> Manifest {
        let input = try FileHandle(forReadingFrom: archive)
        defer { try? input.close() }
        let manifest = try readManifest(from: input, archiveSize: try size(of: archive))
        for entry in manifest.files {
            var hasher = SHA256()
            var remaining = entry.size
            while remaining > 0 {
                guard let chunk = try input.read(upToCount: Int(min(remaining, chunkSize))), !chunk.isEmpty else {
                    throw Failure.sizeMismatch
                }
                hasher.update(data: chunk)
                remaining -= Int64(chunk.count)
            }
            guard hex(hasher.finalize()) == entry.sha256 else { throw Failure.checksumMismatch(entry.path) }
        }
        if let extra = try input.read(upToCount: 1), !extra.isEmpty { throw Failure.sizeMismatch }
        return manifest
    }

    /// Совпадает ли папка копии с описанием в точности: тот же набор файлов, размеры и SHA-256.
    /// Посторонние файлы вне состава копии (например, отметка «Проверена») не учитываются.
    static func folderMatches(_ folder: URL, manifest: Manifest, fileManager: FileManager = .default) -> Bool {
        guard let files = try? collectFiles(in: folder, storeName: manifest.storeName, fileManager: fileManager),
              files.map(\.0).sorted() == manifest.files.map(\.path).sorted() else { return false }
        let expected = Dictionary(manifest.files.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        for (path, url) in files {
            guard let entry = expected[path], let actual = try? digest(of: url),
                  actual.0 == entry.size, actual.1 == entry.sha256 else { return false }
        }
        return true
    }

    // MARK: - Проверки

    /// Правила описания: формат, версии, пути, повторы, размеры.
    static func validate(_ manifest: Manifest) throws {
        guard manifest.format == format else { throw Failure.notBackupFile }
        guard manifest.formatVersion == formatVersion else { throw Failure.unsupportedFormat(manifest.formatVersion) }
        guard supportedSchemaVersions.contains(manifest.schemaVersion) else { throw Failure.unsupportedSchema(manifest.schemaVersion) }
        guard isSafeName(manifest.storeName), manifest.storeName == StoreBackup.defaultStoreName else {
            throw Failure.invalidManifest("store name")
        }
        guard !manifest.files.isEmpty, manifest.files.count <= maxFileCount else {
            throw Failure.invalidManifest("file count")
        }
        let roots = allowedRoots(storeName: manifest.storeName)
        var seen = Set<String>()
        for entry in manifest.files {
            guard isSafePath(entry.path, roots: roots) else { throw Failure.invalidManifest("path: \(entry.path)") }
            // Повторы без учёта регистра: на iPhone разные по регистру имена могут совпасть.
            guard seen.insert(entry.path.lowercased()).inserted else { throw Failure.invalidManifest("duplicate: \(entry.path)") }
            guard entry.size >= 0, entry.size <= maxTotalSize else { throw Failure.invalidManifest("size: \(entry.path)") }
            guard entry.sha256.count == 64, entry.sha256.allSatisfy({ "0123456789abcdef".contains($0) }) else {
                throw Failure.invalidManifest("checksum: \(entry.path)")
            }
        }
        // Сумма без переполнения: каждый размер ≤ maxTotalSize, а файлов ≤ maxFileCount.
        guard totalSize(of: manifest) <= maxTotalSize else { throw Failure.invalidManifest("total size") }
        guard manifest.files.contains(where: { $0.path == manifest.storeName && $0.size > 0 }) else {
            throw Failure.invalidManifest("no store file")
        }
        // Файл базы не может лежать «внутри» другого файла: путь-файл не должен быть папкой другого пути.
        for entry in manifest.files where seen.contains(where: { $0.hasPrefix(entry.path.lowercased() + "/") }) {
            throw Failure.invalidManifest("file used as folder: \(entry.path)")
        }
    }

    /// Разрешённые первые части пути: файл базы, `-wal`, `-shm` и папка внешних данных SwiftData.
    static func allowedRoots(storeName: String) -> Set<String> {
        let base = (storeName as NSString).deletingPathExtension
        return [storeName, storeName + "-wal", storeName + "-shm", "." + base + "_SUPPORT"]
    }

    static func isSafePath(_ path: String, roots: Set<String>) -> Bool {
        guard !path.isEmpty, path.utf8.count <= maxPathLength,
              !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\u{0}") else { return false }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let first = parts.first, roots.contains(first) else { return false }
        // Файлы базы — только на верхнем уровне; вложенные пути — только в папке внешних данных.
        if parts.count > 1 && !first.hasSuffix("_SUPPORT") { return false }
        if parts.count == 1 && first.hasSuffix("_SUPPORT") { return false }
        return parts.allSatisfy(isSafeName)
    }

    private static func isSafeName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\u{0}")
    }

    /// Сумма размеров файлов; при переполнении — Int64.max (такой архив отклоняется).
    static func totalSize(of manifest: Manifest) -> Int64 {
        var total: Int64 = 0
        for entry in manifest.files {
            let (sum, overflow) = total.addingReportingOverflow(max(entry.size, 0))
            if overflow { return .max }
            total = sum
        }
        return total
    }

    // MARK: - Внутреннее

    private static let chunkSize: Int64 = 1024 * 1024

    private static func readManifest(from input: FileHandle, archiveSize: Int64) throws -> Manifest {
        var raw = Data()
        return try readManifest(from: input, archiveSize: archiveSize, raw: &raw)
    }

    private static func readManifest(from input: FileHandle, archiveSize: Int64, raw: inout Data) throws -> Manifest {
        guard archiveSize >= Int64(magic.count + 4),
              try input.read(upToCount: magic.count) == magic,
              let lengthData = try input.read(upToCount: 4), lengthData.count == 4 else {
            throw Failure.notBackupFile
        }
        let length = lengthData.reduce(0) { ($0 << 8) | Int($1) }
        guard length > 0, length <= maxManifestSize,
              Int64(magic.count + 4 + length) <= archiveSize,
              let manifestData = try input.read(upToCount: length), manifestData.count == length else {
            throw Failure.invalidManifest("length")
        }
        raw = manifestData
        let manifest: Manifest
        do {
            manifest = try decoder().decode(Manifest.self, from: manifestData)
        } catch {
            throw Failure.invalidManifest("json")
        }
        try validate(manifest)
        guard Int64(magic.count + 4 + length) + totalSize(of: manifest) == archiveSize else { throw Failure.sizeMismatch }
        return manifest
    }

    /// Файлы копии в стабильном порядке: файл базы первым. Только обычные файлы, без ссылок.
    private static func collectFiles(in folder: URL, storeName: String, fileManager: FileManager) throws -> [(String, URL)] {
        var result: [(String, URL)] = []
        let roots = allowedRoots(storeName: storeName)
        for root in [storeName, storeName + "-wal", storeName + "-shm"] {
            let url = folder.appendingPathComponent(root)
            if isRegularFile(url, fileManager: fileManager) { result.append((root, url)) }
        }
        guard result.first?.0 == storeName else { throw Failure.invalidManifest("no store file") }
        if let support = roots.first(where: { $0.hasSuffix("_SUPPORT") }) {
            let supportURL = folder.appendingPathComponent(support, isDirectory: true)
            if let enumerator = fileManager.enumerator(
                at: supportURL, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
            ) {
                var nested: [(String, URL)] = []
                let base = supportURL.standardizedFileURL.path + "/"
                for case let url as URL in enumerator {
                    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                    let full = url.standardizedFileURL.path
                    guard full.hasPrefix(base) else { continue }
                    nested.append((support + "/" + String(full.dropFirst(base.count)), url))
                }
                result += nested.sorted { $0.0 < $1.0 }
            }
        }
        return result
    }

    private static func isRegularFile(_ url: URL, fileManager: FileManager) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
        return values.isRegularFile == true && values.isSymbolicLink != true
    }

    private static func digest(of url: URL) throws -> (Int64, String) {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hasher = SHA256()
        var size: Int64 = 0
        while let chunk = try input.read(upToCount: Int(chunkSize)), !chunk.isEmpty {
            hasher.update(data: chunk)
            size += Int64(chunk.count)
        }
        return (size, hex(hasher.finalize()))
    }

    private static func size(of url: URL) throws -> Int64 {
        (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
