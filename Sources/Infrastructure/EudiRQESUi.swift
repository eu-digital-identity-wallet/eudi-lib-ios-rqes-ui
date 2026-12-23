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
  @MainActor private var viewController: UIViewController?
  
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
    
    await resetCache()
    await updateSelectionDocument(
      with: .init(
        documentName: fileUrl.lastPathComponent,
        uri: fileUrl
      )
    )
    await setState(.initial(try Self.getConfig()))
    
    try await launcSDK(on: container, animated: animated)
  }
  
  /// Continues the signing after the browser has sent the user back to the host app.
  ///
  /// - Throws: ``EudiRQESUiError/invalidState(_:)`` if there is no signing session, for example
  ///   because it has ended or iOS has closed the host app in the meantime.
  @MainActor
  public func resume(
    on container: UIViewController,
    authorizationCode: String,
    animated: Bool = true
  ) async throws {
    
    let nextState = try await calculateNextState()
    
    self.router.clear()
    
    await setState(nextState)
    await updateAuthorizationCode(with: authorizationCode)
    
    try await launcSDK(on: container, animated: animated)
  }
  
  /// Ends the signing session, for example when the user logs out of the host app.
  ///
  /// The SDK closes its screen, forgets the document and the authorization with the QTSP, and
  /// deletes the signed document. A redirect that arrives later is refused, until
  /// ``initiate(on:fileUrl:animated:)`` starts a new session. The SDK does the same by itself when
  /// the user finishes or cancels the signing.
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
    await setState(.none)
    await resetCache()
    await pause(animated: animated)
  }
  
  /// Closes the screen of the SDK, together with a dialog or a share sheet that is open over it.
  @MainActor
  func pause(animated: Bool = true) async {
    getViewController()?.presentingViewController?.dismiss(animated: animated)
  }
  
  func updateSelectionDocument(with document: DocumentData? = nil) async {
    session = session.copy(document: document)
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
  
  /// Throws if this session has ended. A step calls it after it has waited for the QTSP, so that a
  /// late answer cannot get into the next session.
  func requireSession(_ id: UUID) throws {
    guard session.id == id else {
      throw EudiRQESUiError.invalidState(getState().id)
    }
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
  
  @MainActor
  func getViewController() -> UIViewController? {
    return self.viewController
  }
  
  @MainActor
  func setViewController(_ viewController: UIViewController) {
    self.viewController = viewController
  }
  
  @MainActor
  func launcSDK(
    on container: UIViewController,
    animated: Bool
  ) async throws {
    await setViewController(try self.router.nextView(for: getState()))
    if let viewController = getViewController() {
      container.present(viewController, animated: animated)
    }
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
  
  func setState(_ state: State) {
    self.state = state
  }
  
  func resetCache() async {
    session = SessionData()
    rqesService = nil
    rqesServiceAuthorized = nil
    rqesServiceCredentialAuthorized = nil
    FileManager.default.deleteSignedDocuments()
  }
  
  func updateAuthorizationCode(with code: String) async {
    session = session.copy(code: code)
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
