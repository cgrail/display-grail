import Foundation

struct CommandError: LocalizedError {
    let tool: String
    let status: Int32
    let output: String

    var errorDescription: String? {
        "\(tool) failed with status \(status): \(output.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}

/// Runs a tool of macOS from `/usr/bin` and returns its output. Throws if the status is not 0.
@Sendable func runCommand(_ tool: String, _ arguments: [String]) async throws -> String {
    try await withCheckedThrowingContinuation { continuation in
        // The wait blocks its thread, so it must not run on a thread of Swift concurrency.
        DispatchQueue.global(qos: .utility).async {
            continuation.resume(with: Result { try runAndWait(tool, arguments) })
        }
    }
}

private func runAndWait(_ tool: String, _ arguments: [String]) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/\(tool)")
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw CommandError(tool: tool, status: process.terminationStatus, output: output)
    }
    return output
}
