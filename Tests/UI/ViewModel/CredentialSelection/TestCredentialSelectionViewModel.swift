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
import Cuckoo
import RqesKit
import RQESLib
@testable import EudiRQESUi

@MainActor
final class TestCredentialSelectionViewModel: XCTestCase {
  var interactor: MockRQESInteractor!
  var router: MockRouterGraph!
  var eudiRQESUi: EudiRQESUi!
  var viewModel: CredentialSelectionViewModel<MockRouterGraph>!

  override func setUp() async throws {
    self.interactor = MockRQESInteractor()
    self.router = MockRouterGraph()
    self.viewModel = CredentialSelectionViewModel(
      router: router,
      interactor: interactor
    )
  }

  override func tearDown() async throws {
    self.interactor = nil
    self.router = nil
    self.viewModel = nil
  }

  func testInitiate_WhenCredentialsFetchSucceeds_ThenUpdatesState() async throws {
    // Given
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()
    let expectedCredentials = [expectedCredentialInfo]

    stub(interactor) { stub in
      when(stub.fetchCredentials()).thenReturn(.success(expectedCredentials))
    }

    // When
    await viewModel.initiate()

    // Then
    let state = viewModel.viewState
    XCTAssertFalse(state.isLoading)
    XCTAssertEqual(state.credentials.count, expectedCredentials.count)
    XCTAssertEqual(state.credentialInfos.count, expectedCredentials.count)
    XCTAssertNil(state.error)
  }

  func testInitiate_WhenTheQtspHasNoCertificate_ThenSaysSoAndCancelLeaves() async {
    // Given
    stub(interactor) { stub in
      when(stub.fetchCredentials()).thenReturn(.success([]))
    }
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    // When
    await viewModel.initiate()

    // Then
    let state = viewModel.viewState
    XCTAssertFalse(state.isLoading)
    XCTAssertEqual(state.error?.title, .genericErrorMessage)
    XCTAssertEqual(state.error?.description, .genericErrorCertificatesNotFound)

    // When
    state.error?.cancelAction?()

    // Then
    verify(router).pop()
  }

  func testInitiate_WhenFetchCredentialsFailure_ThenSetErrorState() async {
    // Given
    let error = EudiRQESUiError.unableToFetchCredentials
    stub(interactor) { stub in
      when(stub.fetchCredentials()).thenThrow(error)
    }

    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    // When
    await viewModel.initiate()

    // Then
    guard let cancelAction = viewModel.viewState.error?.cancelAction else {
      XCTFail("cancelAction should not be nil")
      return
    }
    cancelAction()

    let state = viewModel.viewState
    XCTAssertEqual(state.error?.title, .genericErrorMessage)
    XCTAssertEqual(state.error?.description, .genericServiceErrorMessage)

    verify(router).pop()
  }

  func testInitiate_WhenFetchCredentialsReturnsError_ThenSetErrorState() async {
    // Given
    let error = EudiRQESUiError.unableToFetchCredentials
    stub(interactor) { stub in
      when(stub.fetchCredentials()).thenReturn(.failure(error))
    }

    // When
    await viewModel.initiate()

    // Then
    let state = viewModel.viewState
    XCTAssertEqual(state.error?.title, .genericErrorMessage)
    XCTAssertEqual(state.error?.description, .genericServiceErrorMessage)
  }

  func testSetCertificate_WhenViewStateHasCredentialInfos_ThenSaveCertificateCalled() async throws{
    // Given
    let expectation = XCTestExpectation(description: "SaveCertificate called")

    let credentialDataUIModel = CredentialDataUIModel(id: "id", name: .custom("description"))
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()
    let expectedCredentialInfos = [expectedCredentialInfo]

    viewModel.setState {
      $0.copy(
        isLoading: false,
        credentials: expectedCredentialInfos.map { $0.toUi() },
        credentialInfos: expectedCredentialInfos
      )
      .copy(error: nil)
    }

    stub(interactor) { stub in
      when(stub.saveCertificate(any())).then { _ in
        expectation.fulfill()
      }
    }

    // When
    viewModel.setCertificate(credentialDataUIModel)

    // Then
    await fulfillment(of: [expectation], timeout: 1.0)
    verify(interactor).saveCertificate(any())
  }

  func testNextStep_WhenOpenCredentialAuthrorizationURLFailure_ThenSetErrorState() async {
    // Given
    let config = MockEudiRQESUiConfig()
    stub(config) { mock in
      when(mock.theme.get).thenReturn(AppTheme())
    }
    
    self.eudiRQESUi = .init(
      config: config,
      router: router
    )

    let error = EudiRQESUiError.noDocumentProvided
    stub(interactor) { stub in
      when(stub.openCredentialAuthrorizationURL())
        .thenThrow(error)
    }
    
    let (exp, capturedStates) = beginObservation(
      { self.viewModel.viewState },
      targetCount: 2,
      includeInitial: false
    )

    // When
    viewModel.nextStep()

    await waitUntil { self.viewModel.viewState.error != nil }

    // Then
    guard let cancelAction = viewModel.viewState.error?.cancelAction else {
      XCTFail("CancelAction should not be nil")
      return
    }

    cancelAction()

    await fulfillment(of: [exp], timeout: 1.0)

    let states = capturedStates()
    
    guard let firstState = states.first, let lastState = states.last else {
      XCTFail("Expected error in state, but was nil")
      return
    }

    XCTAssertNotNil(firstState, "Should have captured a state with error")
    XCTAssertEqual(firstState.error?.title, .genericErrorMessage)
    XCTAssertEqual(firstState.error?.description, .genericServiceErrorMessage)

    XCTAssertNil(lastState.error)
  }

  func testNextStep_WhenInvoked_ThenShowsTheLoaderUntilTheResult() async {
    // Given
    viewModel.setState { $0.copy(isLoading: false) }

    stub(interactor) { stub in
      when(stub.openCredentialAuthrorizationURL())
        .thenThrow(EudiRQESUiError.noDocumentProvided)
    }

    // When
    viewModel.nextStep()

    // Then
    XCTAssertTrue(viewModel.viewState.isLoading)

    await waitUntil { self.viewModel.viewState.error != nil }
    XCTAssertFalse(viewModel.viewState.isLoading)
  }

  func testNextStep_WhenTheBrowserOpens_ThenTheScreenClosesAfterwards() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    let authorizationUrl = try XCTUnwrap(URL(string: "https://test"))
    var openedUrl: URL?
    var dismissCountWhileOpening: Int?
    viewModel = CredentialSelectionViewModel(router: router, interactor: interactor) { url in
      openedUrl = url
      dismissCountWhileOpening = presenter.dismissCount
      return true
    }
    stubAuthorization(url: authorizationUrl)

    // When
    viewModel.nextStep()
    await waitUntil { presenter.dismissCount > 0 }

    // Then
    XCTAssertEqual(openedUrl, authorizationUrl)
    XCTAssertEqual(dismissCountWhileOpening, 0)
    XCTAssertEqual(presenter.dismissCount, 1)
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, never()).cancelAuthorization()
  }

  /// The screen of the SDK is open and the authorization page has a link that no app opens.
  ///
  /// Expected result:
  /// The screen stays open and shows the error, and cancelling the error clears it.
  func testNextStep_WhenTheBrowserCannotOpen_ThenTheScreenStaysAndShowsTheError() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    try stubAuthorization(url: XCTUnwrap(URL(string: "rqes-x-test-unknown://example.com")))

    // When
    viewModel.nextStep()
    await waitUntil { self.viewModel.viewState.error != nil }

    // Then
    XCTAssertEqual(viewModel.viewState.error?.description, .unableToOpenBrowser)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertEqual(presenter.dismissCount, 0)
    verify(interactor).cancelAuthorization()

    // When
    viewModel.viewState.error?.cancelAction?()

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }

  func testErrorAction_WhenTheBrowserCouldNotOpen_ThenItIsOpenedAgain() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    var results = [false, true]
    viewModel = CredentialSelectionViewModel(router: router, interactor: interactor) { _ in
      results.removeFirst()
    }
    try stubAuthorization(url: XCTUnwrap(URL(string: "https://test")))
    viewModel.nextStep()
    await waitUntil { self.viewModel.viewState.error != nil }

    // When
    viewModel.viewState.error?.action?()
    await waitUntil { presenter.dismissCount > 0 }

    // Then
    XCTAssertTrue(results.isEmpty)
    XCTAssertEqual(presenter.dismissCount, 1)
    XCTAssertNil(viewModel.viewState.error)
  }

  func testErrorAction_WhenInvoked_ThenRetriesAndRecoversState() async throws {
    // Given
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()
    let expectedCredentials = [expectedCredentialInfo]

    stub(interactor) { stub in
      when(stub.fetchCredentials())
        .thenThrow(EudiRQESUiError.unableToFetchCredentials)
        .thenReturn(.success(expectedCredentials))
    }

    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    let (exp, capturedStates) = beginObservation(
      { self.viewModel.viewState },
      targetCount: 3,
      includeInitial: false
    )

    // When
    await viewModel.initiate()
    await waitUntil { capturedStates().count == 1 }

    // Then
    guard let retryAction = viewModel.viewState.error?.action else {
      XCTFail("Retry action should not be nil")
      return
    }
    retryAction()

    await fulfillment(of: [exp], timeout: 1.0)

    let states = capturedStates()
    guard let firstState = states.first, let lastState = states.last else {
      XCTFail("Expected error in state, but was nil")
      return
    }

    XCTAssertNotNil(firstState.error)
    XCTAssertTrue(states.contains { $0.isLoading && $0.error == nil })

    XCTAssertNil(lastState.error)
    XCTAssertFalse(lastState.isLoading)
    XCTAssertEqual(lastState.credentials.count, expectedCredentials.count)
    XCTAssertEqual(lastState.credentialInfos.count, expectedCredentials.count)
  }
}

@MainActor
private extension TestCredentialSelectionViewModel {
  func stubAuthorization(url: URL) {
    stub(interactor) { stub in
      when(stub.openCredentialAuthrorizationURL()).thenReturn(url)
      when(stub.cancelAuthorization()).thenDoNothing()
    }
  }
}
