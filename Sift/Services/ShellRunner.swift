import Foundation

/// Uruchamia narzędzia systemowe bez powłoki (bez interpretacji argumentów).
enum ShellRunner {
    struct Output: Sendable {
        let status: Int32
        let stdout: String
        let stderr: String
        var succeeded: Bool { status == 0 }
    }

    enum RunError: LocalizedError {
        case missingExecutable(String)

        var errorDescription: String? {
            switch self {
            case let .missingExecutable(path): String(localized: "Nie znaleziono programu: \(path)")
            }
        }
    }

    static func run(_ executable: String, _ arguments: [String], environment: [String: String]? = nil) async throws -> Output {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw RunError.missingExecutable(executable)
        }
        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            if let environment {
                process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
            }
            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr
            process.standardInput = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                // Oba strumienie czytamy równolegle, żeby pełny bufor jednego nie zablokował procesu.
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    errData = stderr.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                let outData = stdout.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                process.waitUntilExit()
                continuation.resume(returning: Output(
                    status: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self)
                ))
            }
        }
    }
}
