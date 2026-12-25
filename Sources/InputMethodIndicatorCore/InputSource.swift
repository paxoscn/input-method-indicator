import Carbon
import Foundation

/// Read-only access to the macOS Text Input Sources (TIS) API.
///
/// This is the same API that `im-select` uses: `TISCopyCurrentKeyboardInputSource()`
/// returns the input source currently selected for keyboard input, and
/// `kTISPropertyInputSourceID` gives its stable identifier such as
/// `com.apple.keylayout.ABC` or `im.rime.inputmethod.Squirrel.Hans`.
public enum InputSource {
    /// Identifier of the currently selected keyboard input source, or `nil` if
    /// the system did not return one.
    public static func currentIdentifier() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return nil
        }
        return identifier(of: source)
    }

    /// Identifiers of all enabled, selectable keyboard input sources, sorted
    /// alphabetically. Useful when writing a config file.
    public static func availableIdentifiers() -> [String] {
        let options = [kTISPropertyInputSourceIsEnabled as String: true] as CFDictionary
        guard let list = TISCreateInputSourceList(options, true)?.takeRetainedValue() as? [TISInputSource] else {
            return []
        }
        let identifiers = list.compactMap { identifier(of: $0) }
        return Array(Set(identifiers)).sorted()
    }

    static func identifier(of source: TISInputSource) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }
}

/// Watches the selected input source.
///
/// Instant updates come from the distributed `kTISNotifySelectedKeyboardInputSourceChanged`
/// notification. A low-frequency poll runs as a safety net for cases where the
/// notification is missed (for example while the login window or secure input
/// is active).
public final class InputSourceMonitor {
    /// Called on the main thread whenever the selected input source changes
    /// (and once right after `start()`).
    public var onChange: ((String?) -> Void)?

    public private(set) var currentIdentifier: String?
    public private(set) var pollInterval: TimeInterval

    private var notificationObserver: NSObjectProtocol?
    private var pollTimer: Timer?
    private var isRunning = false

    public init(pollInterval: TimeInterval = 0.4) {
        self.pollInterval = pollInterval
    }

    deinit {
        stop()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true

        let notificationName = NSNotification.Name(
            rawValue: kTISNotifySelectedKeyboardInputSourceChanged as String
        )
        notificationObserver = DistributedNotificationCenter.default().addObserver(
            forName: notificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }

        currentIdentifier = InputSource.currentIdentifier()
        onChange?(currentIdentifier)
        schedulePollTimer()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        if let observer = notificationObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            notificationObserver = nil
        }
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// Updates the fallback polling interval without interrupting observation.
    public func setPollInterval(_ interval: TimeInterval) {
        guard interval != pollInterval else { return }
        pollInterval = interval
        if isRunning {
            schedulePollTimer()
        }
    }

    /// Re-reads the current input source and notifies only if it changed.
    public func refresh() {
        let identifier = InputSource.currentIdentifier()
        guard identifier != currentIdentifier else { return }
        currentIdentifier = identifier
        onChange?(identifier)
    }

    private func schedulePollTimer() {
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer.tolerance = min(0.1, pollInterval / 4)
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }
}
