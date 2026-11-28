import Foundation

@MainActor
final class StudySpeechListener: StudyListener {
  private var backend: StudyTranscriptionBackend?
  private var modelInstallation: Task<Void, Error>?
  private var analyzerLocale: Locale?

  func prepare(language: StudyLanguage, allowServer: Bool) async throws -> StudyListeningRoute {
    analyzerLocale = nil
    try await StudyVoicePermissions.requestMicrophone()
    if #available(iOS 26.0, *),
      let locale = await SpeechAnalyzerTranscriber.supportedLocale(for: language)
    {
      if await SpeechAnalyzerTranscriber.isModelReady(for: locale) {
        analyzerLocale = locale
        return .onDevice
      }
      startModelInstallation(for: locale)
    }
    try await StudyVoicePermissions.requestSpeechRecognition()
    return try LegacySpeechTranscriber.route(for: language, allowServer: allowServer)
  }

  func startListening(language: StudyLanguage, allowServer: Bool) async throws {
    cancelListening()
    do {
      try StudyAudioSession.activate()
    } catch {
      throw StudyListenerError.audioUnavailable
    }
    let backend = try makeBackend(language: language, allowServer: allowServer)
    self.backend = backend
    do {
      try await backend.start()
    } catch {
      backend.cancel()
      if self.backend === backend { self.backend = nil }
      throw Self.listenerError(from: error)
    }
  }

  func finishListening() async throws -> String {
    guard let backend else { throw StudyListenerError.nothingHeard }
    self.backend = nil

    let transcript: String
    do {
      transcript = try await backend.finish()
    } catch {
      throw Self.listenerError(from: error)
    }
    let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw StudyListenerError.nothingHeard }
    return trimmed
  }

  func cancelListening() {
    backend?.cancel()
    backend = nil
  }

  private func makeBackend(
    language: StudyLanguage,
    allowServer: Bool
  ) throws -> StudyTranscriptionBackend {
    if #available(iOS 26.0, *), let analyzerLocale {
      return SpeechAnalyzerTranscriber(locale: analyzerLocale)
    }
    return try LegacySpeechTranscriber(language: language, allowServer: allowServer)
  }

  @available(iOS 26.0, *)
  private func startModelInstallation(for locale: Locale) {
    guard modelInstallation == nil else { return }
    // The system retries a failed download on its own; prepare() checks the status again next time.
    modelInstallation = Task { try await SpeechAnalyzerTranscriber.installModel(for: locale) }
  }

  private static func listenerError(from error: Error) -> StudyListenerError {
    error as? StudyListenerError ?? .recognitionFailed
  }
}
