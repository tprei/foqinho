import AuthenticationServices
import Combine
import Foundation

@MainActor
final class StudySettingsModel: ObservableObject {
  private struct ModelDraft: Equatable {
    var endpointURL: String
    var modelID: String
    var responseFormat: StudyProviderConfiguration.ResponseFormat
  }

  @Published private(set) var display: StudySettingsDisplay

  private let settings: StudyProviderSettingsStore
  private let library: StudyLibrary
  private var saved: ModelDraft
  private var draft: ModelDraft
  private var apiKeyDraft = ""
  private var isAPIKeySaved = false
  private var isSigningIn = false
  private var validation: StudyValidationDisplay?
  private var importState: StudyImportDisplay = .idle
  private var documents: [StudyDocumentSummary] = []

  init(settings: StudyProviderSettingsStore, library: StudyLibrary) {
    self.settings = settings
    self.library = library
    let configuration = settings.load().configuration
    if let configuration = configuration {
      saved = ModelDraft(
        endpointURL: configuration.baseURL.absoluteString,
        modelID: configuration.model,
        responseFormat: configuration.responseFormat
      )
    } else {
      saved = ModelDraft(
        endpointURL: StudyProviderConfiguration.openRouterEndpoint,
        modelID: StudyProviderConfiguration.openRouterModel,
        responseFormat: .jsonSchema
      )
    }
    draft = saved
    display = StudySettingsDisplay(endpointURL: saved.endpointURL, modelID: saved.modelID)
    refresh()
  }

  func apply(_ edit: StudySettingsEdit) {
    switch edit {
    case .endpointURL(let value): draft.endpointURL = value
    case .modelID(let value): draft.modelID = value
    case .responseFormat(let value): draft.responseFormat = value
    case .apiKey(let value): apiKeyDraft = value
    case .language(let language): update { $0.language = language }
    case .allowServerSpeech(let isAllowed): update { $0.allowsServerSpeech = isAllowed }
    }
    validation = nil
    publish()
  }

  func save() {
    guard
      let configuration = StudyProviderConfiguration.make(
        baseURL: draft.endpointURL, model: draft.modelID, responseFormat: draft.responseFormat)
    else {
      validation = .error("Use an https:// endpoint and a model ID. Plain HTTP isn't supported.")
      publish()
      return
    }

    do {
      let key = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
      if !key.isEmpty {
        try StudyCredentialStore.save(apiKey: key, host: configuration.host)
      }
      guard try StudyCredentialStore.apiKey(host: configuration.host) != nil else {
        validation = .error("Add the API key for \(configuration.host).")
        publish()
        return
      }
      var current = settings.load()
      current.configuration = configuration
      try settings.save(current)
    } catch {
      validation = .error("Couldn't save the model settings.")
      publish()
      return
    }

    apiKeyDraft = ""
    saved = ModelDraft(
      endpointURL: configuration.baseURL.absoluteString,
      modelID: configuration.model,
      responseFormat: configuration.responseFormat
    )
    draft = saved
    validation = .success("Saved. The key is in the Keychain for \(configuration.host).")
    refresh()
  }

  func signInToOpenRouter(authenticate: (URL) async throws -> URL) async {
    guard !isSigningIn else { return }
    let request = OpenRouterSignIn()
    isSigningIn = true
    validation = nil
    publish()

    let callback: URL
    do {
      callback = try await authenticate(request.authorizationURL)
    } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
      isSigningIn = false
      publish()
      return
    } catch {
      isSigningIn = false
      validation = .error("Couldn't open the OpenRouter sign-in.")
      publish()
      return
    }

    let key: String
    do {
      key = try await request.exchange(callback: callback)
    } catch {
      isSigningIn = false
      switch error {
      case .missingCode:
        validation = .error("OpenRouter didn't send a sign-in code. Try again.")
      case .network:
        validation = .error("Couldn't reach OpenRouter. Check your connection and try again.")
      case .httpStatus(let status):
        validation = .error("OpenRouter refused the sign-in (HTTP \(status)). Try again.")
      case .malformedResponse:
        validation = .error("OpenRouter sent an unexpected reply. Try again.")
      }
      publish()
      return
    }

    let modelID: String
    if StudyProviderConfiguration.make(
      baseURL: draft.endpointURL,
      model: draft.modelID,
      responseFormat: .jsonSchema
    )?.isOpenRouter == true {
      modelID = draft.modelID
    } else {
      modelID = StudyProviderConfiguration.openRouterModel
    }

    guard
      let configuration = StudyProviderConfiguration.make(
        baseURL: StudyProviderConfiguration.openRouterEndpoint,
        model: modelID,
        responseFormat: .jsonSchema
      )
    else {
      isSigningIn = false
      validation = .error("Couldn't save the model settings.")
      publish()
      return
    }

    do {
      try StudyCredentialStore.save(apiKey: key, host: configuration.host)
      var current = settings.load()
      current.configuration = configuration
      try settings.save(current)
    } catch {
      isSigningIn = false
      validation = .error("Couldn't save the OpenRouter key.")
      publish()
      return
    }

    isSigningIn = false
    apiKeyDraft = ""
    saved = ModelDraft(
      endpointURL: configuration.baseURL.absoluteString,
      modelID: configuration.model,
      responseFormat: configuration.responseFormat
    )
    draft = saved
    validation = .success("Signed in to OpenRouter. The key is in the Keychain.")
    refresh()
  }

  func deleteAPIKey() {
    guard let configuration = settings.load().configuration else { return }
    do {
      try StudyCredentialStore.delete(host: configuration.host)
      if configuration.isOpenRouter {
        validation = .success(
          "Removed the OpenRouter key from this iPhone. Delete it on openrouter.ai/keys to revoke it."
        )
      } else {
        validation = .success("Deleted the key for \(configuration.host).")
      }
    } catch {
      validation = .error("Couldn't delete the key.")
    }
    refresh()
  }

  func revoke(host: String) {
    do {
      try settings.revokeConsent(host: host)
    } catch {
      validation = .error("Couldn't revoke \(host).")
    }
    refresh()
  }

  func deleteDocument(id: UUID) {
    do {
      try library.delete(id: id)
    } catch {
      importState = .failed("Couldn't delete that document.")
    }
    refresh()
  }

  func importDocument(from url: URL) async {
    importState = .importing
    publish()
    do {
      _ = try await library.importDocument(from: url, now: Date())
      importState = .idle
    } catch {
      importState = .failed(error.localizedDescription)
    }
    refresh()
  }

  func importFailed() {
    importState = .failed("Foqos couldn't open that file.")
    publish()
  }

  private func update(_ change: (inout StudyProviderSettingsStore.Settings) -> Void) {
    var current = settings.load()
    change(&current)
    do {
      try settings.save(current)
    } catch {
      validation = .error("Couldn't save that setting.")
    }
  }

  private func refresh() {
    do {
      documents = try library.documents()
    } catch {
      documents = []
      importState = .failed("Couldn't read the study library.")
    }
    if let host = settings.load().configuration?.host {
      do {
        isAPIKeySaved = try StudyCredentialStore.apiKey(host: host) != nil
      } catch {
        isAPIKeySaved = false
        validation = .error("Couldn't read the Keychain.")
      }
    } else {
      isAPIKeySaved = false
    }
    publish()
  }

  private func publish() {
    let current = settings.load()
    let hasUnsavedChanges = draft != saved || !apiKeyDraft.isEmpty
    display = StudySettingsDisplay(
      endpointURL: draft.endpointURL,
      modelID: draft.modelID,
      responseFormat: draft.responseFormat,
      apiKey: apiKeyDraft,
      isAPIKeySaved: isAPIKeySaved,
      canSave: hasUnsavedChanges,
      hasUnsavedChanges: hasUnsavedChanges,
      validation: validation,
      language: current.language,
      consentedHosts: current.consentedHosts,
      allowServerSpeech: current.allowsServerSpeech,
      documents: documents,
      importState: importState,
      recentUnlocks: Array(StudyUnlockGrantStore.grants().prefix(20)),
      isOpenRouterSignedIn: current.configuration?.isOpenRouter == true && isAPIKeySaved,
      isSigningIn: isSigningIn
    )
  }
}
