/*
 * Copyright (c) 2026 European Commission
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
import UIKit
import os
import RqesKit

public final actor EudiRQESUi {
  
  private static let _shared = OSAllocatedUnfairLock<EudiRQESUi?>(initialState: nil)
  private static let _config = OSAllocatedUnfairLock<(any EudiRQESUiConfig)?>(initialState: nil)
  private static let _theme = OSAllocatedUnfairLock<ThemeManager?>(initialState: nil)
  
  @MainActor private let router: any RouterGraph
  @MainActor private weak var viewController: UIViewController?
  
  private var state: State = .none
  private var session = SessionData()
  private var rqesService: RQESService?
  private var rqesServiceAuthorized: RQESServiceAuthorized?
  private var rqesServiceCredentialAuthorized: (any RQESServiceCredentialAuthorizedProtocol & Sendable)?
  
  @MainActor
  @discardableResult
  public init(config: any EudiRQESUiConfig) {
    FileManager.default.deleteSignedDocuments()
    DIGraph.shared.load()
    self.router = RouterGraphImpl()
    let theme = ThemeManager(theme: config.theme)
    Self._config.withLock { $0 = config }
    Self._theme.withLock { $0 = theme }
    Self._shared.withLock { $0 = self }
  }
  
  @MainActor
  init(
    config: any EudiRQESUiConfig,
    router: any RouterGraph,
    state: State = .none,
    session: SessionData = .init(),
    rqesService: RQESService? = nil,
    rqesServiceAuthorized: RQESServiceAuthorized? = nil
  ) {
    self.router = router
    self.session = session
    self.state = state
    self.rqesService = rqesService
    self.rqesServiceAuthorized = rqesServiceAuthorized
    let theme = ThemeManager(theme: config.theme)
    Self._config.withLock { $0 = config }
    Self._theme.withLock { $0 = theme }
    Self._shared.withLock { $0 = self }
  }
  
  @MainActor
  public func initiate(
    on container: UIViewController,
    fileUrl: URL,
    animated: Bool = true
  ) async throws {
    
    self.router.clear()
    
    let state = try await startSession(
      with: .init(
        documentName: fileUrl.lastPathComponent,
        uri: fileUrl
      )
    )
    
    try launcSDK(on: container, state: state, animated: animated)
  }
  
  /// Continues the signing after the browser has sent the user back to the host app. Nothing happens
  /// if the SDK does not wait for the browser, for example because the redirect arrives twice.
  ///
  /// - Parameter authorizationState: The `state` of the redirect. When you pass it, the SDK also ignores
  ///   a redirect that answers another authorization request, and goes on waiting for its own.
  /// - Throws: ``EudiRQESUiError/invalidState(_:)`` if there is no signing session, for example
  ///   because it has ended or iOS has closed the host app in the meantime.
  @MainActor
  public func resume(
    on container: UIViewController,
    authorizationCode: String,
    authorizationState: String? = nil,
    animated: Bool = true
  ) async throws {
    
    guard
      let state = try await continueSession(
        with: authorizationCode,
        authorizationState: authorizationState
      )
    else {
      return
    }
    
    self.router.clear()
    
    try launcSDK(on: container, state: state, animated: animated)
  }
  
  /// Ends the signing session, for example when the user logs out of the host app.
  ///
  /// The SDK closes its screen, forgets the document and the authorization with the QTSP, and
  /// deletes the signed document. A redirect that arrives later is refused. The SDK does the same by
  /// itself when the user finishes or cancels the signing.
  @MainActor
  public func reset(animated: Bool = true) async {
    await cancel(animated: animated)
  }
}

public extension EudiRQESUi {
  
  nonisolated static func instance() throws -> EudiRQESUi {
    guard let instance = Self._shared.withLock({ $0 }) else {
      throw EudiRQESUiError.notInitialized
    }
    return instance
  }
}

extension EudiRQESUi {
  
  nonisolated static func requireInstance() -> EudiRQESUi {
    guard let instance = Self._shared.withLock({ $0 }) else {
      fatalError(EudiRQESUiError.notInitialized.localizedDescription)
    }
    return instance
  }
  
  nonisolated static func requireConfig() -> (any EudiRQESUiConfig) {
    guard let config = Self._config.withLock({ $0 }) else {
      fatalError(EudiRQESUiError.notInitialized.localizedDescription)
    }
    return config
  }
  
  nonisolated static func requireTheme() -> (any ThemeProtocol) {
    guard let theme = Self._theme.withLock({ $0 })?.theme else {
      fatalError(EudiRQESUiError.notInitialized.localizedDescription)
    }
    return theme
  }
  
  @MainActor
  func cancel(animated: Bool = true) async {
    await endSession()
    await pause(animated: animated)
  }
  
  /// Closes the screen of the SDK, together with a dialog or a share sheet that is open over it. While
  /// the screen is closing, a second call would close the screen of the host below it.
  @MainActor
  func pause(animated: Bool = true) async {
    guard let viewController, !viewController.isBeingDismissed else { return }
    viewController.presentingViewController?.dismiss(animated: animated)
  }
  
  func updateQTSP(with qtsp: QTSPData? = nil) async {
    session = session.copy(qtsp: qtsp)
  }
  
  func updateCertificate(with certificate: CredentialInfo) async {
    session = session.copy(certificate: certificate)
  }
  
  func updateCredentialInfo(with info: [CredentialInfo], sessionId: UUID) throws {
    try requireSession(sessionId)
    session = session.copy(credentialCertificate: info)
  }
  
  func getCredentialInfo() -> [CredentialInfo]? {
    return session.credentialCertificate
  }
  
  func getSessionData() -> SessionData {
    return self.session
  }
  
  func getState() -> State {
    return self.state
  }
  
  func getRQESService() -> RQESService? {
    self.rqesService
  }
  
  func setRQESService(_ service: RQESService?) {
    self.rqesService = service
  }
  
  func getRQESServiceAuthorized() -> RQESServiceAuthorized? {
    self.rqesServiceAuthorized
  }
  
  func setRQESServiceAuthorized(_ service: RQESServiceAuthorized, sessionId: UUID) throws {
    try requireSession(sessionId)
    self.rqesServiceAuthorized = service
  }
  
  func getRQESServiceCredentialAuthorized() -> (any RQESServiceCredentialAuthorizedProtocol & Sendable)? {
    self.rqesServiceCredentialAuthorized
  }
  
  func setRQESServiceCredentialAuthorized(
    _ service: any RQESServiceCredentialAuthorizedProtocol & Sendable,
    sessionId: UUID
  ) throws {
    try requireSession(sessionId)
    self.rqesServiceCredentialAuthorized = service
  }
  
  /// Keeps the signed document, which then takes the place of the original one in the session. If
  /// the session has ended in the meantime, the signed document is deleted.
  func keepSignedDocument(
    _ document: Document,
    documentName: String,
    sessionId: UUID
  ) throws -> Document {
    do {
      try requireSession(sessionId)
      let fileURL = try FileManager.default.keepSignedDocument(
        at: document.fileURL,
        documentName: documentName
      )
      session = session.copy(
        document: DocumentData(documentName: documentName, uri: fileURL)
      )
      return Document(id: document.id, fileURL: fileURL)
    } catch {
      try? FileManager.default.removeItem(at: document.fileURL)
      throw error
    }
  }
  
  /// Lets ``resume(on:authorizationCode:authorizationState:animated:)`` continue this session once,
  /// with the answer to this authorization request. A step calls it before it opens the browser.
  func waitForCallback(of authorizationUrl: URL, sessionId: UUID) throws {
    try requireSession(sessionId)
    let components = URLComponents(url: authorizationUrl, resolvingAgainstBaseURL: false)
    session = session.copy(
      authorizationState: components?.queryItems?.first { $0.name == "state" }?.value,
      isWaitingForCallback: true
    )
  }
  
  /// Ignores a redirect again, because the browser did not open.
  func stopWaitingForCallback() {
    session = session.copy(isWaitingForCallback: false)
  }

  func getRssps() throws -> [QTSPData] {
    return try Self.getConfig().rssps
  }
}

private extension EudiRQESUi {
  
  nonisolated static func getConfig() throws -> (any EudiRQESUiConfig) {
    guard let config = Self._config.withLock({ $0 }) else {
      throw EudiRQESUiError.notInitialized
    }
    return config
  }
  
  /// Presents the screen. If the SDK already has a screen open with `container`, that one shows the
  /// new content, because UIKit does not open a second screen while the first one is opening, and
  /// otherwise the user could not close the first one any more. A screen that the SDK has open
  /// elsewhere, such as in another window, is closed. A screen of the SDK that is just closing cannot
  /// present anything, so its presenter does it instead.
  @MainActor
  func launcSDK(
    on container: UIViewController,
    state: State,
    animated: Bool
  ) throws {
    let viewController = try self.router.nextView(for: state)
    var container = container
    if let openScreen = self.viewController, let presenter = openScreen.presentingViewController {
      if openScreen.isBeingDismissed {
        container = container === openScreen ? presenter : container
      } else if openScreen.isOpen(with: container) {
        openScreen.show(only: viewController)
        return
      } else {
        presenter.dismiss(animated: false)
      }
    }
    self.viewController = viewController
    container.present(viewController, animated: animated)
  }
  
  func calculateNextState() throws -> State {
    switch getState() {
    case .none:
      throw EudiRQESUiError.invalidState(getState().id)
    case .initial, .rssps:
      return .credentials
    case .credentials:
      return .sign
    case .sign:
      return .view
    case .view:
      return .view
    }
  }
  
  /// Starts a session in one step, so that nothing else can change it in between.
  func startSession(with document: DocumentData) throws -> State {
    resetCache()
    session = session.copy(document: document)
    state = .initial(try Self.getConfig())
    return state
  }
  
  /// Continues the session with the answer of the browser in one step, so that it cannot end in
  /// between. Any app can open the callback link, so an answer that nobody waits for is ignored:
  /// the result is then `nil`. Both authorizations of a session have the same `state`, so the code
  /// tells whether the first answer arrives again while the second one is open.
  func continueSession(with code: String, authorizationState: String?) throws -> State? {
    let nextState = try calculateNextState()
    guard
      session.isWaitingForCallback,
      code != session.code,
      authorizationState == nil || authorizationState == session.authorizationState
    else {
      return nil
    }
    state = nextState
    session = session.copy(code: code, isWaitingForCallback: false)
    return state
  }
  
  func endSession() {
    state = .none
    resetCache()
  }
  
  func resetCache() {
    session = SessionData()
    rqesService = nil
    rqesServiceAuthorized = nil
    rqesServiceCredentialAuthorized = nil
    FileManager.default.deleteSignedDocuments()
  }
  
  /// Throws if this session has ended. A step calls it after it has waited for the QTSP, so that a
  /// late answer cannot get into the next session.
  func requireSession(_ id: UUID) throws {
    guard session.id == id else {
      throw EudiRQESUiError.invalidState(getState().id)
    }
  }
}

extension EudiRQESUi {
  enum State: Equatable, Sendable {
    
    case none
    case initial(any EudiRQESUiConfig)
    case rssps
    case credentials
    case sign
    case view
    
    var id: String {
      return switch self {
      case .none:
        "none"
      case .initial:
        "initial"
      case .rssps:
        "rssps"
      case .credentials:
        "credentials"
      case .sign:
        "sign"
      case .view:
        "view"
      }
    }
    
    public static func == (lhs: State, rhs: State) -> Bool {
      return lhs.id == rhs.id
    }
  }
}
