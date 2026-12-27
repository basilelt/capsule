import Foundation

struct ShellResult {
    let status: Int32
    let output: String

    var ok: Bool { status == 0 }
    var trimmed: String { output.trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum Shell {
    static func run(_ executable: URL, _ arguments: [String], env: [String: String] = [:]) async throws -> ShellResult {
        try await Task.detached {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return ShellResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
        }.value
    }

    @discardableResult
    static func check(_ executable: URL, _ arguments: [String], env: [String: String] = [:]) async throws -> ShellResult {
        let result = try await run(executable, arguments, env: env)
        guard result.ok else {
            throw CapsuleError("\(executable.lastPathComponent) \(arguments.first ?? "") failed: \(result.trimmed.suffix(400))")
        }
        return result
    }
}
