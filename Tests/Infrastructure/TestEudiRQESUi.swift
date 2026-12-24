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
import XCTest
import UIKit
import Cuckoo
@testable import EudiRQESUi

final class TestEudiRQESUi: XCTestCase {
  
  var router: MockRouterGraph!
  var config: MockEudiRQESUiConfig!
  var eudiRQESUi: EudiRQESUi!
  
  override func setUp() async throws {
    
    self.router = MockRouterGraph()
    self.config = MockEudiRQESUiConfig()
    
    stub(config) { mock in
      when(mock.theme.get).thenReturn(AppTheme())
    }
    
    self.eudiRQESUi = await .init(
      config: config,
      router: router
    )
  }
  
  override func tearDown() {
    self.router = nil
    self.config = nil
    self.eudiRQESUi = nil
  }
  
  func testInitiate_WhenRouterGraphClearAndNextViewCalled_ThenVerifyStateAndCacheAndRouter() async throws {

    // Given
    let controller = await UIViewController()
    let expectedDocumentData = TestConstants.mockDocumentData
    let expectedState = EudiRQESUi.State.initial(self.config)
    
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.nextView(for: expectedState)).thenReturn(controller)
    }
    
    // When
    try await self.eudiRQESUi.initiate(on: UIViewController(), fileUrl: expectedDocumentData.uri)
    
    // Then
    verify(router).clear()
    verify(router).nextView(for: expectedState)
    
    let authService = await eudiRQESUi.getRQESServiceAuthorized()
    let service = await eudiRQESUi.getRQESService()
    XCTAssertNil(service)
    XCTAssertNil(authService)
    
    let session = await eudiRQESUi.getSessionData()
    XCTAssertEqual(session.document, expectedDocumentData)
    
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, expectedState)
    
  }
  
  func testResume_WhenRouterGraphClearAndNextViewCalled_ThenVerifyStateAndCacheAndRouter() async throws {

    // Given
    let controller = await UIViewController()
    let expectedAuthCode = "123145"
    let expectedState = EudiRQESUi.State.credentials

    self.eudiRQESUi = await .init(
      config: self.config,
      router: self.router,
      state: .rssps,
      session: .init(isWaitingForCallback: true)
    )

    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.nextView(for: expectedState)).thenReturn(controller)
    }

    // When
    try await self.eudiRQESUi.resume(on: UIViewController(), authorizationCode: expectedAuthCode)

    // Then
    verify(router).clear()
    verify(router).nextView(for: expectedState)

    let session = await eudiRQESUi.getSessionData()
    XCTAssertEqual(session.code, expectedAuthCode)

    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, expectedState)

  }

  func testResume_WhenThereIsNoSession_ThenThrowsAndShowsNothing() async {
    // Given
    let container = await UIViewController()

    // When
    do {
      try await self.eudiRQESUi.resume(on: container, authorizationCode: "test")
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(
        error.localizedDescription,
        EudiRQESUiError.invalidState(EudiRQESUi.State.none.id).localizedDescription
      )
    }
    verify(router, never()).clear()
    let code = await eudiRQESUi.getSessionData().code
    XCTAssertNil(code)
  }

  func testResume_WhenNoAnswerIsExpected_ThenTheSessionStaysAsItIs() async throws {
    // Given
    let container = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .credentials,
      session: TestConstants.mockSession
    )

    // When
    try await self.eudiRQESUi.resume(on: container, authorizationCode: "test")

    // Then
    verify(router, never()).clear()
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .credentials)
    let session = await eudiRQESUi.getSessionData()
    XCTAssertNil(session.code)
    XCTAssertEqual(session.document, TestConstants.mockDocumentData)
  }

  func testResume_WhenTheAnswerArrivesTwice_ThenOnlyTheFirstOneCounts() async throws {
    // Given
    let container = await UIViewController()
    let screen = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .rssps,
      session: .init(isWaitingForCallback: true)
    )
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    try await self.eudiRQESUi.resume(on: container, authorizationCode: "first")

    // When
    try await self.eudiRQESUi.resume(on: container, authorizationCode: "second")

    // Then
    verify(router, times(1)).nextView(for: any())
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .credentials)
    let code = await eudiRQESUi.getSessionData().code
    XCTAssertEqual(code, "first")
  }

  func testResume_WhenTheAnswerBelongsToAnotherAuthorization_ThenGoesOnWaiting() async throws {
    // Given
    let container = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .rssps,
      session: .init(authorizationState: "own", isWaitingForCallback: true)
    )

    // When
    try await self.eudiRQESUi.resume(
      on: container,
      authorizationCode: "test",
      authorizationState: "other"
    )

    // Then
    verify(router, never()).clear()
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .rssps)
    let session = await eudiRQESUi.getSessionData()
    XCTAssertNil(session.code)
    XCTAssertTrue(session.isWaitingForCallback)
  }

  func testResume_WhenTheAnswerBelongsToTheOpenAuthorization_ThenContinues() async throws {
    // Given
    let container = await UIViewController()
    let screen = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .rssps,
      session: .init(authorizationState: "own", isWaitingForCallback: true)
    )
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }

    // When
    try await self.eudiRQESUi.resume(
      on: container,
      authorizationCode: "test",
      authorizationState: "own"
    )

    // Then
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .credentials)
    let session = await eudiRQESUi.getSessionData()
    XCTAssertEqual(session.code, "test")
    XCTAssertFalse(session.isWaitingForCallback)
  }

  func testResume_WhenTheFirstAnswerArrivesAgainDuringTheSecondAuthorization_ThenGoesOnWaiting() async throws {
    // Given
    let container = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .credentials,
      session: .init(code: "first", authorizationState: "own", isWaitingForCallback: true)
    )

    // When
    try await self.eudiRQESUi.resume(
      on: container,
      authorizationCode: "first",
      authorizationState: "own"
    )

    // Then
    verify(router, never()).clear()
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .credentials)
    let isWaitingForCallback = await eudiRQESUi.getSessionData().isWaitingForCallback
    XCTAssertTrue(isWaitingForCallback)
  }

  func testResume_WhenTheHostAppPassesNoState_ThenContinues() async throws {
    // Given
    let container = await UIViewController()
    let screen = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .rssps,
      session: .init(authorizationState: "own", isWaitingForCallback: true)
    )
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }

    // When
    try await self.eudiRQESUi.resume(on: container, authorizationCode: "test")

    // Then
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .credentials)
    let code = await eudiRQESUi.getSessionData().code
    XCTAssertEqual(code, "test")
  }

  func testResume_WhenTheSessionWasReset_ThenThrows() async {
    // Given
    let container = await UIViewController()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .credentials,
      session: .init(document: TestConstants.mockDocumentData, isWaitingForCallback: true)
    )
    await eudiRQESUi.reset()

    // When
    let result: Void? = try? await self.eudiRQESUi.resume(on: container, authorizationCode: "test")

    // Then
    XCTAssertNil(result)
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .none)
  }

  func testCalculateNextState_WhenStartingFromInitial_ThenReturnsCredentials() async throws {
    // Then
    try await runResumeTransition(
      startingFrom: .initial(self.config),
      expectedNext: .credentials
    )
  }

  func testCalculateNextState_WhenStartingFromCredentials_ThenReturnsSign() async throws {
    // Then
    try await runResumeTransition(
      startingFrom: .credentials,
      expectedNext: .sign
    )
  }

  func testCalculateNextState_WhenStartingFromSign_ThenReturnsView() async throws {
    // Then
    try await runResumeTransition(
      startingFrom: .sign,
      expectedNext: .view
    )
  }

  func testCalculateNextState_WhenStartingFromView_ThenReturnsView() async throws {
    // Then
    try await runResumeTransition(
      startingFrom: .view,
      expectedNext: .view
    )
  }

  func testStateEquality_WhenComparingAllCases_ThenUsesIdComparison() {
    // Then
    XCTAssertEqual(EudiRQESUi.State.none, .none)
    XCTAssertEqual(EudiRQESUi.State.initial(config), .initial(config))
    XCTAssertEqual(EudiRQESUi.State.rssps, .rssps)
    XCTAssertEqual(EudiRQESUi.State.credentials, .credentials)
    XCTAssertEqual(EudiRQESUi.State.sign, .sign)
    XCTAssertEqual(EudiRQESUi.State.view, .view)
    XCTAssertNotEqual(EudiRQESUi.State.none, .initial(config))
  }

  func testCancel_WhenInvoked_ThenResetsStateAndSessionAndServices() async {

    // Given
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .initial(config),
      session: TestConstants.mockSession
    )

    let initialSession = await eudiRQESUi.getSessionData()
    XCTAssertNotNil(initialSession.document)

    // When
    await eudiRQESUi.cancel()

    // Then
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .none)

    let session = await eudiRQESUi.getSessionData()
    XCTAssertNil(session.document)
    XCTAssertNil(session.qtsp)
    XCTAssertNil(session.code)

    let service = await eudiRQESUi.getRQESService()
    XCTAssertNil(service)

    let authService = await eudiRQESUi.getRQESServiceAuthorized()
    XCTAssertNil(authService)
  }

  /// 1. A signing is open, for example because the user tapped the button of the host twice.
  /// 2. The host starts another one, over the screen of the SDK or over its own.
  ///
  /// Expected result:
  /// The open screen shows the new signing, and closes at the end.
  @MainActor
  func testInitiate_WhenTheScreenOfAnEarlierSigningIsOpen_ThenItShowsTheNewOne() async throws {

    // Given
    let presenter = RecordingViewController()
    let openScreen = StubPresentedViewController(presenter: presenter)
    let newScreen = UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(openScreen, newScreen)
    }
    openScreen.embed(UIViewController())
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // When
    try await eudiRQESUi.initiate(
      on: openScreen,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertEqual(openScreen.children, [newScreen])
    XCTAssertEqual(openScreen.view.subviews, [newScreen.view])
    XCTAssertEqual(presenter.presentedScreens, [openScreen])
    XCTAssertEqual(presenter.dismissCount, 0)

    // When
    await eudiRQESUi.reset()

    // Then
    XCTAssertEqual(presenter.dismissCount, 1)
  }

  @MainActor
  func testInitiate_WhenTheScreenOfAnEarlierSigningIsClosed_ThenPresentsTheNewOne() async throws {

    // Given
    let presenter = RecordingViewController()
    let closedScreen = StubPresentedViewController(presenter: presenter)
    let newScreen = UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(closedScreen, newScreen)
    }
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )
    await eudiRQESUi.reset()

    // When
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertTrue(closedScreen.children.isEmpty)
    XCTAssertEqual(presenter.presentedScreens, [closedScreen, newScreen])
  }

  /// 1. A signing is open, and the host replaces its screens or uses another window.
  /// 2. The host starts a signing there.
  ///
  /// Expected result:
  /// The new signing opens where the host asked for it, and the earlier screen closes.
  @MainActor
  func testInitiate_WhenTheOpenScreenIsElsewhere_ThenClosesItAndPresentsTheNewOne() async throws {

    // Given
    let earlierPresenter = RecordingViewController()
    let presenter = RecordingViewController()
    let earlierScreen = StubPresentedViewController(presenter: earlierPresenter)
    let newScreen = UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(earlierScreen, newScreen)
    }
    try await eudiRQESUi.initiate(
      on: earlierPresenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // When
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertEqual(earlierPresenter.dismissCount, 1)
    XCTAssertTrue(earlierScreen.children.isEmpty)
    XCTAssertEqual(presenter.presentedScreens, [newScreen])
  }

  @MainActor
  func testInitiate_WhenTheGivenScreenIsClosing_ThenItsPresenterPresentsTheNewOne() async throws {

    // Given
    let presenter = RecordingViewController()
    let closingScreen = StubPresentedViewController(presenter: presenter)
    let newScreen = UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(closingScreen, newScreen)
    }
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )
    closingScreen.isClosing = true

    // When
    try await eudiRQESUi.initiate(
      on: closingScreen,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertTrue(closingScreen.children.isEmpty)
    XCTAssertEqual(presenter.presentedScreens, [closingScreen, newScreen])
    XCTAssertEqual(presenter.dismissCount, 0)
  }

  @MainActor
  func testInitiate_WhenAnotherScreenIsClosing_ThenPresentsOnTheGivenOne() async throws {

    // Given
    let earlierPresenter = RecordingViewController()
    let presenter = RecordingViewController()
    let closingScreen = StubPresentedViewController(presenter: earlierPresenter)
    let newScreen = UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(closingScreen, newScreen)
    }
    try await eudiRQESUi.initiate(
      on: earlierPresenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )
    closingScreen.isClosing = true

    // When
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertEqual(earlierPresenter.presentedScreens, [closingScreen])
    XCTAssertEqual(presenter.presentedScreens, [newScreen])
  }

  @MainActor
  func testIsOpen_WhenAnotherScreenIsOpen_ThenReturnsFalse() {

    // Given
    let presenter = RecordingViewController()
    let otherScreen = StubPresentedViewController(presenter: presenter)
    let screen = UIViewController()
    presenter.present(otherScreen, animated: false)

    // When
    let isOpen = screen.isOpen(with: otherScreen)

    // Then
    XCTAssertFalse(isOpen)
    XCTAssertTrue(otherScreen.isOpen(with: presenter))
  }

  @MainActor
  func testShow_WhenADialogIsOpen_ThenClosesIt() {

    // Given
    let screen = RecordingViewController()
    let newContent = UIViewController()
    screen.present(StubPresentedViewController(presenter: screen), animated: false)

    // When
    screen.show(only: newContent)

    // Then
    XCTAssertEqual(screen.dismissCount, 1)
    XCTAssertEqual(screen.children, [newContent])
  }

  @MainActor
  func testShow_WhenADialogIsClosing_ThenTheScreenStaysOpen() {

    // Given
    let screen = RecordingViewController()
    let dialog = StubPresentedViewController(presenter: screen)
    let newContent = UIViewController()
    screen.present(dialog, animated: false)
    dialog.isClosing = true

    // When
    screen.show(only: newContent)

    // Then
    XCTAssertEqual(screen.dismissCount, 0)
    XCTAssertEqual(screen.children, [newContent])
  }

  @MainActor
  func testReset_WhenTheScreenIsClosing_ThenTheScreenOfTheHostStaysOpen() async throws {

    // Given
    let presenter = RecordingViewController()
    let screen = StubPresentedViewController(presenter: presenter)
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    try await eudiRQESUi.initiate(
      on: presenter,
      fileUrl: TestConstants.mockDocumentData.uri
    )
    screen.isClosing = true

    // When
    await eudiRQESUi.reset()

    // Then
    XCTAssertEqual(presenter.dismissCount, 0)
  }

  @MainActor
  func testReset_WhenTheScreenIsOpen_ThenItsPresenterClosesIt() async throws {

    // Given
    let presenter = RecordingViewController()
    let screen = StubPresentedViewController(presenter: presenter)
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    try await eudiRQESUi.initiate(
      on: UIViewController(),
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // When
    await eudiRQESUi.reset()

    // Then
    XCTAssertEqual(presenter.dismissCount, 1)
  }

  @MainActor
  func testReset_WhenCalledTwice_ThenClosesTheScreenOnce() async throws {

    // Given
    let presenter = RecordingViewController()
    let screen = StubPresentedViewController(presenter: presenter)
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    try await eudiRQESUi.initiate(
      on: UIViewController(),
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // When
    await eudiRQESUi.reset()
    await eudiRQESUi.reset()

    // Then
    XCTAssertEqual(presenter.dismissCount, 1)
  }

  /// UIKit ignores a dismissal while the screen is still opening.
  @MainActor
  func testReset_WhenTheScreenDidNotClose_ThenTheNextResetClosesIt() async throws {

    // Given
    let presenter = RecordingViewController(isDismissalIgnored: true)
    let screen = StubPresentedViewController(presenter: presenter)
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    try await eudiRQESUi.initiate(
      on: UIViewController(),
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // When
    await eudiRQESUi.reset()
    await eudiRQESUi.reset()

    // Then
    XCTAssertEqual(presenter.dismissCount, 2)
  }

  func testReset_WhenThereIsASignedDocument_ThenDeletesIt() async throws {

    // Given
    let signedDocument = try makeSignedDocument()

    // When
    await eudiRQESUi.reset()

    // Then
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedDocument.path(percentEncoded: false)))
  }

  func testInitiate_WhenAnEarlierSessionLeftASignedDocument_ThenDeletesIt() async throws {

    // Given
    let signedDocument = try makeSignedDocument()
    let screen = await UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }

    // When
    try await eudiRQESUi.initiate(
      on: UIViewController(),
      fileUrl: TestConstants.mockDocumentData.uri
    )

    // Then
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedDocument.path(percentEncoded: false)))
  }

  func testInit_WhenAnEarlierSessionLeftASignedDocument_ThenDeletesIt() async throws {

    // Given
    let signedDocument = try makeSignedDocument()

    // When
    _ = await EudiRQESUi(config: config)

    // Then
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedDocument.path(percentEncoded: false)))
  }

  func testReset_WhenTheCredentialIsAuthorized_ThenForgetsTheSessionAndTheAuthorizations() async throws {

    // Given
    let authorizedService = await TestConstants.getMockAuthorizedService()
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .sign,
      session: TestConstants.mockSession,
      rqesServiceAuthorized: authorizedService
    )
    try await eudiRQESUi.setRQESServiceCredentialAuthorized(
      StubRQESServiceCredentialAuthorized(),
      sessionId: TestConstants.mockSession.id
    )

    // When
    await eudiRQESUi.reset()

    // Then
    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, .none)

    let session = await eudiRQESUi.getSessionData()
    XCTAssertNil(session.document)

    let service = await eudiRQESUi.getRQESServiceAuthorized()
    XCTAssertNil(service)

    let credential = await eudiRQESUi.getRQESServiceCredentialAuthorized()
    XCTAssertNil(credential)
  }

  func testRequireConfig_WhenInitialized_ThenReturnsConfig() {
    // When
    let returnedConfig = EudiRQESUi.requireConfig()

    // Then
    XCTAssertTrue((returnedConfig as AnyObject) === (self.config as AnyObject))
  }

  func testRequireTheme_WhenInitialized_ThenReturnsTheme() {
    // When
    let theme = EudiRQESUi.requireTheme()

    // Then
    XCTAssertTrue(theme is AppTheme)
  }

  func testInstance_WhenInitialized_ThenReturnsSameInstance() throws {
    // When
    let returned = try EudiRQESUi.instance()

    // Then
    XCTAssertTrue(returned === self.eudiRQESUi)
  }

  /// Uses the public init that wires DIGraph and RouterGraphImpl.
  @MainActor
  func testInit_WhenUsingThePublicInit_ThenSetsTheSharedInstance() async throws {

    // When
    let newInstance = EudiRQESUi(config: config)

    // Then
    let returned = try EudiRQESUi.instance()
    XCTAssertTrue(returned === newInstance)
  }

  /// Waits for the unstructured Task of the cancel to complete.
  func testOnCancel_WhenCalledOnViewModel_ThenTriggersEudiRQESUiCancel() async {

    // Given
    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: .initial(config),
      session: TestConstants.mockSession
    )

    let viewModel = await DocumentSelectionViewModel(
      router: router,
      interactor: MockRQESInteractor()
    )

    // When
    await viewModel.onCancel()

    // Then
    let end = Date().addingTimeInterval(2.0)
    while Date() < end {
      let document = await eudiRQESUi.getSessionData().document
      if document == nil { break }
      try? await Task.sleep(nanoseconds: 20_000_000)
    }

    let finalState = await eudiRQESUi.getState()
    XCTAssertEqual(finalState, .none)

    let finalSession = await eudiRQESUi.getSessionData()
    XCTAssertNil(finalSession.document)
  }
}

private extension TestEudiRQESUi {

  func runResumeTransition(
    startingFrom initialState: EudiRQESUi.State,
    expectedNext: EudiRQESUi.State
  ) async throws {

    let controller = await UIViewController()

    self.eudiRQESUi = await .init(
      config: config,
      router: router,
      state: initialState,
      session: .init(isWaitingForCallback: true)
    )

    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.nextView(for: expectedNext)).thenReturn(controller)
    }

    try await self.eudiRQESUi.resume(on: UIViewController(), authorizationCode: "test")

    let state = await eudiRQESUi.getState()
    XCTAssertEqual(state, expectedNext)
  }
}

private extension TestEudiRQESUi {

  func makeSignedDocument() throws -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data("signed".utf8).write(to: file)
    return try FileManager.default.keepSignedDocument(at: file, documentName: "a.pdf")
  }
}
