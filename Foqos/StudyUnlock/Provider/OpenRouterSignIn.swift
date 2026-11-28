import CryptoKit
import Foundation

struct OpenRouterSignIn {
  enum Failure: Error, Equatable {
    case missingCode, network
    case httpStatus(Int)
    case malformedResponse
  }

  private struct ExchangeResponse: Decodable {
    let key: String
  }

  static let callbackScheme = "foqinho"

  private static let authorizationEndpoint = URL(string: "https://openrouter.ai/auth")!
  private static let keyEndpoint = URL(string: "https://openrouter.ai/api/v1/auth/keys")!

  let authorizationURL: URL
  private let codeVerifier: String

  init() {
    var generator = SystemRandomNumberGenerator()
    let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    codeVerifier = Self.base64URL(Data(bytes))
    let challenge = Self.base64URL(Data(SHA256.hash(data: Data(codeVerifier.utf8))))
    authorizationURL = Self.authorizationEndpoint.appending(queryItems: [
      URLQueryItem(name: "callback_url", value: "\(Self.callbackScheme)://openrouter"),
      URLQueryItem(name: "code_challenge", value: challenge),
      URLQueryItem(name: "code_challenge_method", value: "S256"),
      URLQueryItem(name: "key_label", value: "Foqinho"),
    ])
  }

  func exchange(callback: URL, session: URLSession = .studyProvider) async throws(Failure)
    -> String
  {
    let components = URLComponents(url: callback, resolvingAgainstBaseURL: false)
    let code = components?.queryItems?.first { $0.name == "code" }?.value
    guard let code, !code.isEmpty else { throw .missingCode }

    var request = URLRequest(url: Self.keyEndpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let body: [String: String] = [
      "code": code,
      "code_verifier": codeVerifier,
      "code_challenge_method": "S256",
    ]
    do {
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    } catch {
      throw .malformedResponse
    }

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(
        for: request, delegate: StudyProviderRedirectRefusal())
    } catch {
      throw .network
    }
    guard let http = response as? HTTPURLResponse else { throw .malformedResponse }
    guard http.statusCode == 200 else { throw .httpStatus(http.statusCode) }

    let payload: ExchangeResponse
    do {
      payload = try JSONDecoder().decode(ExchangeResponse.self, from: data)
    } catch {
      throw .malformedResponse
    }
    guard !payload.key.isEmpty else { throw .malformedResponse }
    return payload.key
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
