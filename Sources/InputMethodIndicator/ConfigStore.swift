import Foundation
import InputMethodIndicatorCore

/// Owns the config file on disk: creates the default on first launch, watches
/// for edits, and keeps the last valid configuration when a reload fails.
final class ConfigStore {
    let url: URL
    private(set) var config: IndicatorConfig = .builtinDefault
    private(set) var errorMessage: String?

    private let fileManager = FileManager.default
    private var lastFingerprint: Fingerprint?

    private struct Fingerprint: Equatable {
        let exists: Bool
        let modificationDate: Date?
        let size: UInt64?
        let inode: UInt64?
    }

    init(url: URL) {
        self.url = url
    }

    /// Loads the config, writing the bundled default file first if none exists.
    @discardableResult
    func loadInitial() -> Bool {
        if !fileManager.fileExists(atPath: url.path) {
            do {
                try ConfigLoader.writeDefaultConfig(to: url, fileManager: fileManager)
            } catch {
                config = .builtinDefault
                errorMessage = describe(error)
                lastFingerprint = nil
                return true
            }
        }
        return reload(force: true)
    }

    /// Cheap periodic check (stat + in-memory comparison) used by the UI timer.
    @discardableResult
    func reloadIfNeeded() -> Bool {
        reload(force: false)
    }

    /// Re-reads the config file if its fingerprint changed (or always when
    /// `force` is true). Returns `true` when the effective config or the error
    /// state changed, so the caller knows to refresh the badge and menu.
    ///
    /// On failure the previous valid `config` is kept; only `errorMessage` is
    /// updated. Failed reloads are retried on the next call, which recovers
    /// automatically from editors that write files non-atomically.
    @discardableResult
    func reload(force: Bool = false) -> Bool {
        let fingerprint = currentFingerprint()
        if !force, fingerprint == lastFingerprint {
            return false
        }
        lastFingerprint = fingerprint

        if !fingerprint.exists {
            do {
                try ConfigLoader.writeDefaultConfig(to: url, fileManager: fileManager)
                lastFingerprint = currentFingerprint()
            } catch {
                let message = "配置文件不存在，且无法重新创建：\(describe(error))"
                let changed = (message != errorMessage) || force
                errorMessage = message
                lastFingerprint = nil
                return changed
            }
        }

        do {
            let loaded = try ConfigLoader.load(from: url)
            let changed = (loaded != config) || (errorMessage != nil) || force
            config = loaded
            errorMessage = nil
            return changed
        } catch {
            let message = describe(error)
            let changed = (message != errorMessage) || force
            errorMessage = message
            lastFingerprint = nil
            return changed
        }
    }

    private func currentFingerprint() -> Fingerprint {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              (attributes[.type] as? FileAttributeType) == .typeRegular else {
            return Fingerprint(exists: false, modificationDate: nil, size: nil, inode: nil)
        }
        return Fingerprint(
            exists: true,
            modificationDate: attributes[.modificationDate] as? Date,
            size: (attributes[.size] as? NSNumber)?.uint64Value,
            inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        )
    }

    private func describe(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
