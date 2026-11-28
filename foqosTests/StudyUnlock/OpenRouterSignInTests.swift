import CryptoKit
import XCTest

@testable import foqos

final class OpenRouterSignInTests: XCTestCase {
  override func tearDown() {
    StudyProviderStubProtocol.respond = nil
    StudyProviderStubProtocol.capturedRequest = nil
    StudyProviderStubProtocol.capturedBody = nil
    StudyProviderStubProtocol.redirectTarget = nil
    StudyProviderStubProtocol.requestedURLs = []
    super.tearDown()
  }

  func testExchangePostsTheCodeAndVerifierForTheKey() async throws {
    let signIn = OpenRouterSignIn()
    let callback = try XCTUnwrap(URL(string: "foqinho://openrouter?code=abc123def456"))
    let session = stubbedSession()
    StudyProviderStubProtocol.respond = { _ in (200, Data(#"{"key":"sk-or-v1-secret"}"#.utf8)) }

    let key = try await signIn.exchange(callback: callback, session: session)

    XCTAssertEqual(key, "sk-or-v1-secret")
    let sent = try XCTUnwrap(StudyProviderStubProtocol.capturedRequest)
    XCTAssertEqual(sent.url?.absoluteString, "https://openrouter.ai/api/v1/auth/keys")
    XCTAssertEqual(sent.httpMethod, "POST")
    XCTAssertEqual(sent.value(forHTTPHeaderField: "Content-Type"), "application/json")

    let body = try sentBody()
    XCTAssertEqual(body["code"] as? String, "abc123def456")
    XCTAssertEqual(body["code_challenge_method"] as? String, "S256")
    let verifier = try XCTUnwrap(body["code_verifier"] as? String)
    let expectedChallenge = base64URL(SHA256.hash(data: Data(verifier.utf8)))
    XCTAssertEqual(expectedChallenge, try queryItem("code_challenge", in: signIn.authorizationURL))

    XCTAssertEqual(
      try queryItem("callback_url", in: signIn.authorizationURL), "foqinho://openrouter")
    XCTAssertEqual(try queryItem("code_challenge_method", in: signIn.authorizationURL), "S256")
  }

  func testACallbackWithoutCodeThrowsAndSendsNothing() async throws {
    let signIn = OpenRouterSignIn()
    let callback = try XCTUnwrap(URL(string: "foqinho://openrouter"))

    let failure = await exchangeError(signIn, callback: callback)

    XCTAssertEqual(failure, .missingCode)
    XCTAssertNil(StudyProviderStubProtocol.capturedRequest)
    XCTAssertTrue(StudyProviderStubProtocol.requestedURLs.isEmpty)
  }

  func testForbiddenAndMissingKeyFailTheExchange() async throws {
    let signIn = OpenRouterSignIn()
    let callback = try XCTUnwrap(URL(string: "foqinho://openrouter?code=abc123def456"))

    StudyProviderStubProtocol.respond = { _ in (403, Data()) }
    let forbidden = await exchangeError(signIn, callback: callback)
    XCTAssertEqual(forbidden, .httpStatus(403))

    StudyProviderStubProtocol.respond = { _ in (200, Data(#"{"error":"nope"}"#.utf8)) }
    let keyless = await exchangeError(signIn, callback: callback)
    XCTAssertEqual(keyless, .malformedResponse)
  }

  private func exchangeError(
    _ signIn: OpenRouterSignIn,
    callback: URL
  ) async -> OpenRouterSignIn.Failure? {
    do {
      _ = try await signIn.exchange(callback: callback, session: stubbedSession())
      return nil
    } catch {
      return error
    }
  }

  private func stubbedSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StudyProviderStubProtocol.self]
    return URLSession(configuration: configuration)
  }

  private func sentBody() throws -> [String: Any] {
    let body = try XCTUnwrap(StudyProviderStubProtocol.capturedBody)
    return try XCTUnwrap(try JSONSerialization.jsonObject(with: body) as? [String: Any])
  }

  private func queryItem(_ name: String, in url: URL) throws -> String? {
    let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
    return components.queryItems?.first { $0.name == name }?.value
  }

  private func base64URL(_ digest: SHA256.Digest) -> String {
    Data(digest).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
