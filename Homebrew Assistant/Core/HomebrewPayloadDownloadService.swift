// Download the exact approved resource into a private attempt and verify its bytes.
import Foundation

@MainActor
protocol HomebrewPayloadDownloading {
    func download(
        _ request: HomebrewDownloadRequest,
        into attempt: PreparationAttempt,
        progress: @escaping (Double) -> Void
    ) async throws
}

nonisolated enum HomebrewDownloadError: Error {
    case insecureSourceURL
    case invalidResponse
    case invalidSize
}

nonisolated final class PayloadTransferPolicy: NSObject, URLSessionDownloadDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesWritten > PreparationAttempt.maximumArchiveBytes ||
            totalBytesExpectedToWrite > PreparationAttempt.maximumArchiveBytes {
            downloadTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    static func validate(_ response: URLResponse, expected: URL) throws {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == expected else {
            throw HomebrewDownloadError.invalidResponse
        }
    }
}

struct URLSessionHomebrewPayloadDownloader: HomebrewPayloadDownloading {
    func download(
        _ request: HomebrewDownloadRequest,
        into attempt: PreparationAttempt,
        progress: @escaping (Double) -> Void
    ) async throws {
        guard request.payloadURL.scheme?.lowercased() == "https" else {
            throw HomebrewDownloadError.insecureSourceURL
        }

        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (url, response) = try await session.download(from: request.payloadURL, delegate: PayloadTransferPolicy())
        defer { try? FileManager.default.removeItem(at: url) }
        try PayloadTransferPolicy.validate(response, expected: request.payloadURL)
        try Task.checkCancellation()
        try await verify(url, in: attempt, expected: request.expectedSHA256)
        progress(1)
    }

    @concurrent
    private func verify(_ url: URL, in attempt: PreparationAttempt, expected: String?) async throws {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let size = values.fileSize, (1...PreparationAttempt.maximumArchiveBytes).contains(size) else {
            throw HomebrewDownloadError.invalidSize
        }
        try FileManager.default.moveItem(at: url, to: attempt.archive)
        try SHA256HomebrewPayloadChecksumVerifier().verifyDownloadedPayload(at: attempt.archive, expectedSHA256: expected)
    }
}
