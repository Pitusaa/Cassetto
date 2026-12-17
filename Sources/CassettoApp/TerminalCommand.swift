import CassettoCore
import Foundation

/// The `cassetto` command bundled with the app, and its link in a folder that Terminal searches.
enum TerminalCommand: Equatable {
    case installed(path: String)
    case available
    /// macOS runs apps opened straight from Downloads at a temporary path, so links to them break.
    case moveFirst
    case unavailable

    enum InstallError: Error { case occupied, failed }

    private static let folders = ["/opt/homebrew/bin", "/usr/local/bin"]
    private static let link = "/usr/local/bin/\(CassettoInfo.cliName)"

    static func current(
        app: URL = Bundle.main.bundleURL, folders: [String] = folders
    ) -> TerminalCommand {
        let bundled = bundledCommand(in: app)
        guard FileManager.default.isExecutableFile(atPath: bundled.path) else { return .unavailable }
        let target = bundled.resolvingSymlinksInPath().path
        for folder in folders {
            let candidate = URL(fileURLWithPath: folder).appendingPathComponent(CassettoInfo.cliName)
            if candidate.resolvingSymlinksInPath().path == target { return .installed(path: candidate.path) }
        }
        return app.path.contains("/AppTranslocation/") ? .moveFirst : .available
    }

    /// Absolute when possible: apps such as Claude Desktop do not search Terminal's folders.
    static var path: String {
        switch current() {
        case .installed(let path): path
        case .available: bundledCommand(in: Bundle.main.bundleURL).path
        case .moveFirst, .unavailable: CassettoInfo.cliName
        }
    }

    static func install() async throws {
        let files = FileManager.default
        // Replace only links; never a file that someone else put there.
        if let type = try? files.attributesOfItem(atPath: link)[.type] as? FileAttributeType,
            type != .typeSymbolicLink
        {
            throw InstallError.occupied
        }
        let script = """
            on run argv
            do shell script "/bin/mkdir -p /usr/local/bin && /bin/ln -sfh " & quoted form of item 1 of argv \
            & " " & quoted form of item 2 of argv with administrator privileges
            end run
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script, bundledCommand(in: Bundle.main.bundleURL).path, link]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let status = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Int32, Error>) in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
        guard status == 0 else { throw InstallError.failed }
    }

    private static func bundledCommand(in app: URL) -> URL {
        app.appendingPathComponent("Contents/MacOS/\(CassettoInfo.cliName)")
    }
}
