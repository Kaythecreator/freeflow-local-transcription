import Foundation
import Speech

enum AppleSpeechTranscriptionError: LocalizedError {
    case unavailable
    case authorizationDenied
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Apple Speech recognition is unavailable on this Mac."
        case .authorizationDenied:
            return "Apple Speech permission denied. Enable Speech Recognition in System Settings > Privacy & Security > Speech Recognition."
        case .recognitionFailed(let message):
            return "Apple Speech failed: \(message)"
        }
    }
}

final class AppleSpeechTranscriptionService {
    func transcribe(fileURL: URL) async throws -> String {
        try await requestAuthorizationIfNeeded()

        guard let recognizer = SFSpeechRecognizer(locale: Locale.current), recognizer.isAvailable else {
            throw AppleSpeechTranscriptionError.unavailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = SFSpeechURLRecognitionRequest(url: fileURL)
            request.shouldReportPartialResults = false
            request.requiresOnDeviceRecognition = false

            recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    continuation.resume(throwing: AppleSpeechTranscriptionError.recognitionFailed(error.localizedDescription))
                    return
                }

                guard let result else { return }
                if result.isFinal {
                    continuation.resume(returning: result.bestTranscription.formattedString)
                }
            }
        }
    }

    private func requestAuthorizationIfNeeded() async throws {
        let status = SFSpeechRecognizer.authorizationStatus()
        switch status {
        case .authorized:
            return
        case .denied, .restricted:
            throw AppleSpeechTranscriptionError.authorizationDenied
        case .notDetermined:
            let granted = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { newStatus in
                    continuation.resume(returning: newStatus == .authorized)
                }
            }
            if !granted {
                throw AppleSpeechTranscriptionError.authorizationDenied
            }
        @unknown default:
            throw AppleSpeechTranscriptionError.unavailable
        }
    }
}
