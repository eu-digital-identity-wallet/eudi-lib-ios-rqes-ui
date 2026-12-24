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
final class TestServiceSelectionViewModel: XCTestCase {
  var interactor: MockRQESInteractor!
  var router: MockRouterGraph!
  var viewModel: ServiceSelectionViewModel<MockRouterGraph>!

  override func setUp() async throws {
    self.interactor = MockRQESInteractor()
    self.router = MockRouterGraph()
    self.viewModel = ServiceSelectionViewModel(
      router: router,
      interactor: interactor
    )
  }

  override func tearDown() async throws {
    self.interactor = nil
    self.router = nil
    self.viewModel = nil
  }

  func testInitiate_WhenGetQtspServices_ThenSetState() async {
    // Given
    let qtsp = TestConstants.mockQtspData
    let qtspData = [qtsp]

    stub(interactor) { stub in
      when(stub.getQTSps()).thenReturn(qtspData)
    }

    // When
    await viewModel.initiate()

    // Then
    let state = viewModel.viewState
    XCTAssertNil(state.error)
    XCTAssertFalse(state.isLoading)
    XCTAssertEqual(state.services, qtspData)
  }

  func testInitiate_WhenGetQtspServicesIsEmpty_ThenSetErrorState() async {
    // Given
    stub(interactor) { stub in
      when(stub.getQTSps()).thenReturn([])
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
    XCTAssertNotNil(state.error)
    XCTAssertEqual(state.error?.title, .genericErrorMessage)
    verify(router).pop()
  }

  func testOpenAuthorization_WhenCreateRQESServiceFails_ThenSetErrorState() async {
    // Given
    let expectedError = EudiRQESUiError.noDocumentProvided
    let qtsp = TestConstants.mockQtspData
    viewModel.selectedItem = qtsp

    stub(interactor) { stub in
      when(stub.createRQESService(any())).thenThrow(expectedError)
    }

    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    // When
    viewModel.nextStep()

    await waitUntil{ self.viewModel.viewState.error != nil }

    // Then
    XCTAssertEqual(viewModel.viewState.error?.title, .genericErrorMessage)
    XCTAssertEqual(viewModel.viewState.error?.description, .genericServiceErrorMessage)

    // When
    viewModel.viewState.error?.cancelAction?()

    // Then
    verify(router).pop()
  }

  func testOpenAuthorization_WhenTheBrowserOpens_ThenTheScreenClosesAfterwards() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    let authorizationUrl = try XCTUnwrap(URL(string: "https://test"))
    var openedUrl: URL?
    var dismissCountWhileOpening: Int?
    viewModel = ServiceSelectionViewModel(router: router, interactor: interactor) { url in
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
    verify(interactor).createRQESService(equal(to: TestConstants.mockQtspData))
    verify(interactor).updateQTSP(equal(to: TestConstants.mockQtspData))
    verify(interactor, never()).cancelAuthorization()
  }

  /// 1. The user taps "Proceed", and the SDK prepares the page of the service.
  /// 2. The selection changes before the page is ready.
  ///
  /// Expected result:
  /// The session keeps the service whose page opens.
  func testOpenAuthorization_WhenTheSelectionChangesMeanwhile_ThenKeepsTheServiceOfThePage() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    let authorizationUrl = try XCTUnwrap(URL(string: "https://test"))
    viewModel = ServiceSelectionViewModel(router: router, interactor: interactor) { _ in true }
    stubAuthorization(url: authorizationUrl)

    // When
    viewModel.nextStep()
    viewModel.selectedItem = nil
    await waitUntil { presenter.dismissCount > 0 }

    // Then
    XCTAssertEqual(presenter.dismissCount, 1)
    verify(interactor).updateQTSP(equal(to: TestConstants.mockQtspData))
  }

  func testNextStep_WhenInvoked_ThenShowsTheLoaderUntilTheResult() async {
    // Given
    viewModel.selectedItem = nil

    // When
    viewModel.nextStep()

    // Then
    XCTAssertTrue(viewModel.viewState.isLoading)

    await waitUntil { self.viewModel.viewState.error != nil }
    XCTAssertFalse(viewModel.viewState.isLoading)
  }

  func testOpenAuthorization_WhenSelectedItemIsNil_ThenThrowError() async {
    // Given
    viewModel.selectedItem = nil

    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    let (exp, capturedStates) = beginObservation(
      { self.viewModel.viewState },
      targetCount: 1
    )

    // When
    viewModel.nextStep()

    // Then
    await waitUntil{ self.viewModel.viewState.error != nil }

    guard let cancelAction = viewModel.viewState.error?.cancelAction else {
      XCTFail("cancelAction should not be nil")
      return
    }
    cancelAction()

    await fulfillment(of: [exp], timeout: 2.0)

    let states = capturedStates()
    guard let lastState = states.last else {
      XCTFail("Expected error in state, but was nil")
      return
    }
    XCTAssertNotNil(lastState.error)
    XCTAssertEqual(lastState.error?.title, .genericErrorMessage)

    verify(router).pop()

    verify(interactor, never()).createRQESService(any())
    verify(interactor, never()).openAuthrorizationURL()
    verify(interactor, never()).updateQTSP(any())
  }

  /// The screen of the SDK is open and the authorization page has a link that no app opens.
  ///
  /// Expected result:
  /// The screen stays open and shows the error, and cancelling the error clears it. The session
  /// forgets the service, so the user can choose one again.
  func testOpenAuthorization_WhenTheBrowserCannotOpen_ThenTheScreenStaysAndShowsTheError() async throws {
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
    verify(interactor).updateQTSP(equal(to: nil))

    // When
    viewModel.viewState.error?.cancelAction?()

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }

  func testErrorAction_WhenTheBrowserCouldNotOpen_ThenItIsOpenedAgain() async throws {
    // Given
    let presenter = try await presentScreen(with: router)
    var results = [false, true]
    viewModel = ServiceSelectionViewModel(router: router, interactor: interactor) { _ in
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

  func testErrorAction_WhenInvoked_ThenRetriesAndRecoversState() async {
    // Given
    let qtsp = TestConstants.mockQtspData
    let qtspData = [qtsp]

    stub(interactor) { stub in
      when(stub.getQTSps()).thenReturn([], qtspData)
    }
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
    }

    let (exp, capturedStates) = beginObservation(
      { self.viewModel.viewState },
      targetCount: 2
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

    await waitUntil{ self.viewModel.viewState.error == nil }

    await fulfillment(of: [exp], timeout: 1.0)

    let states = capturedStates()
    guard let firstState = states.first, let lastState = states.last else {
      XCTFail("Expected error in state, but was nil")
      return
    }

    XCTAssertNotNil(firstState.error)

    XCTAssertNil(lastState.error)
    XCTAssertEqual(lastState.services, qtspData)
    XCTAssertFalse(lastState.isLoading)
  }
}

@MainActor
private extension TestServiceSelectionViewModel {
  func stubAuthorization(url: URL) {
    viewModel.selectedItem = TestConstants.mockQtspData
    stub(interactor) { stub in
      when(stub.createRQESService(any())).thenDoNothing()
      when(stub.openAuthrorizationURL()).thenReturn(url)
      when(stub.updateQTSP(any())).thenDoNothing()
      when(stub.cancelAuthorization()).thenDoNothing()
    }
  }
}
