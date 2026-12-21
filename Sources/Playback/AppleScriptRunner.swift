import Foundation

/// Runs the playback sources' AppleScripts one at a time, off the main thread.
///
/// Concurrent `NSAppleScript` runs in one process have returned each other's results, so every source shares
/// this one serial queue. Switching players can leave the previous player's poll still in flight.
enum AppleScriptRunner {
    private static let queue = DispatchQueue(label: "com.lyrisland.applescript", qos: .userInitiated)

    /// Runs `source` and converts its result with `parse` on the script queue.
    /// Returns `nil` if the script fails to compile or run, or if `parse` returns `nil`.
    static func run<Value: Sendable>(
        _ source: String,
        parse: @escaping @Sendable (NSAppleEventDescriptor) -> Value?
    ) async -> Value? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: execute(source).flatMap(parse))
            }
        }
    }

    /// Sends `command` to the app, if it is running. A plain `tell` would launch it.
    static func tell(_ player: PlayerKind, _ command: String) async {
        let source = """
        if application "\(player.scriptingName)" is running then
            tell application "\(player.scriptingName)" to \(command)
        end if
        """
        _ = await run(source) { _ in true }
    }

    /// Synchronous: call only on `queue`.
    private static func execute(_ source: String) -> NSAppleEventDescriptor? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            logDebug("AppleScript execution failed: \(error)")
            return nil
        }
        return result
    }
}
