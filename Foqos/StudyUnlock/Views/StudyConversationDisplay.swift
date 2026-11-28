import Foundation

enum StudyConversationPhase: Equatable {
  case preparing
  case ready
  case listening(elapsedSeconds: Int)
  case transcribing
  case evaluating

  var isListening: Bool {
    if case .listening = self { return true }
    return false
  }

  var canTalk: Bool {
    self == .ready || isListening
  }

  var label: String {
    switch self {
    case .preparing: return "Getting the microphone ready"
    case .ready: return "Ready to talk"
    case .listening: return "Listening"
    case .transcribing: return "Transcribing"
    case .evaluating: return "Evaluating"
    }
  }

  var symbol: String {
    switch self {
    case .preparing: return "mic"
    case .ready: return "mic.fill"
    case .listening: return "waveform"
    case .transcribing: return "text.bubble"
    case .evaluating: return "sparkle.magnifyingglass"
    }
  }

  var elapsedLabel: String? {
    guard case .listening(let seconds) = self else { return nil }
    let elapsed = min(max(seconds, 0), 180)
    return String(format: "%01d:%02d", elapsed / 60, elapsed % 60)
  }
}

struct StudyTranscriptLine: Equatable, Identifiable {
  enum Speaker: Equatable {
    case app
    case you
  }

  let id: String
  let speaker: Speaker
  let text: String
}

struct StudyFailureDisplay: Equatable {
  enum Action: Equatable {
    case tryAgain
    case openSettings

    var label: String {
      switch self {
      case .tryAgain: return "Try again"
      case .openSettings: return "Open Settings"
      }
    }
  }

  let message: String
  let action: Action

  init(message: String, action: Action = .tryAgain) {
    self.message = message
    self.action = action
  }
}

enum StudyConsentDisplay: Equatable {
  case provider(host: String, mode: StudyMode)
  case serverSpeech(language: StudyLanguage)
}

extension StudyListeningRoute {
  var label: String {
    switch self {
    case .onDevice: return "Speech recognized on this iPhone"
    case .server: return "Speech recognized by Apple's servers"
    }
  }

  var symbol: String {
    switch self {
    case .onDevice: return "iphone"
    case .server: return "network"
    }
  }
}

struct StudyConversationDisplay: Equatable {
  let source: StudySource
  let positionLabel: String?
  let question: String
  let heard: String?
  let phase: StudyConversationPhase
  let followUpNumber: Int
  let transcript: [StudyTranscriptLine]
  let failure: StudyFailureDisplay?
  let consent: StudyConsentDisplay?
  let route: StudyListeningRoute?

  init(
    source: StudySource,
    positionLabel: String? = nil,
    question: String,
    heard: String? = nil,
    phase: StudyConversationPhase,
    followUpNumber: Int = 0,
    transcript: [StudyTranscriptLine] = [],
    failure: StudyFailureDisplay? = nil,
    consent: StudyConsentDisplay? = nil,
    route: StudyListeningRoute? = nil
  ) {
    self.source = source
    self.positionLabel = positionLabel
    self.question = question
    self.heard = heard
    self.phase = phase
    self.followUpNumber = followUpNumber
    self.transcript = transcript
    self.failure = failure
    self.consent = consent
    self.route = route
  }
}
