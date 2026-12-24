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
@testable import EudiRQESUi

final class TestRQESInteractor: XCTestCase {
  
  var eudiRQESUi: EudiRQESUi!
  var config: MockEudiRQESUiConfig!
  var rqesController: MockRQESController!
  var interactor: RQESInteractorImpl!
  
  override func setUp() async throws {
    
    self.rqesController = MockRQESController()
    self.config = MockEudiRQESUiConfig()
    
    stub(config) { mock in
      when(mock.theme.get).thenReturn(AppTheme())
      when(mock.transactionLogger.get).thenReturn(nil)
    }
    
    self.eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: TestConstants.mockSession
    )
    
    self.interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
  }
  
  override func tearDown() {
    FileManager.default.deleteSignedDocuments()
    self.eudiRQESUi = nil
    self.rqesController = nil
    self.config = nil
    self.interactor = nil
  }
  
  func testCreateRQESService_WhenQtspSelected_ThenCreateAndCacheService() async throws {
    // When
    try await interactor.createRQESService(TestConstants.mockQtspData)
    
    // Then
    let service = await eudiRQESUi.getRQESService()
    XCTAssertNotNil(service)
  }
  
  func testCreateRQESService_WhenConfigProvidesTransactionLogger_ThenReadLoggerFromConfigAndCreateService() async throws {
    // Given
    let logger = MockTransactionLogger()
    stub(config) { mock in
      when(mock.transactionLogger.get).thenReturn(logger)
    }
    
    // When
    try await interactor.createRQESService(TestConstants.mockQtspData)
    
    // Then
    let service = await eudiRQESUi.getRQESService()
    XCTAssertNotNil(service)
    verify(config).transactionLogger.get()
  }
  
  func testCreateRQESService_WhenQtspSelectedButDocumentDataIsNotCached_ThenThrowError() async throws {
    // Given
    let fileUri = try XCTUnwrap(URL(string: "rqes://no_extension"))
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(document: .init(documentName: "test", uri: fileUri))
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      try await interactor.createRQESService(TestConstants.mockQtspData)
      XCTFail("Error should be thrown here")
    }
    catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.noDocumentProvided.localizedDescription)
    }
  }
  
  func testGetSession_WhenSessionIsCached_ThenReturnSession() async {
    // When
    let session = await interactor.getSession()

    // Then
    XCTAssertNotNil(session)
  }
  
  func testGetQTSps_WhenConfigHasValues_ThenReturnQtsps() async {
    // Given
    stub(config) { mock in
      when(mock.rssps.get).thenReturn(
        [TestConstants.mockQtspData]
      )
    }
    
    // When
    let qtsps = await interactor.getQTSps()

    // Then
    XCTAssertTrue(!qtsps.isEmpty)
  }
  
  func testFetchCredentials_WhenCodeIsCached_ThenReturnCredentialInfoArray() async throws {
    // Given
    let expectedAuthCode = "12345"
    let mockAuthService = await TestConstants.getMockAuthorizedService()
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()
    
    stub(rqesController) { mock in
      when(mock.authorizeService(any())).thenReturn(
        mockAuthService
      )
    }
    
    stub(rqesController) { mock in
      when(mock.getCredentialsList()).thenReturn(
        [expectedCredentialInfo]
      )
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: expectedAuthCode)
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    let credentials = try await interactor.fetchCredentials().get()
    
    // Then
    XCTAssertFalse(credentials.isEmpty)
    
    let service = await eudiRQESUi.getRQESServiceAuthorized()
    XCTAssertNotNil(service)
  }
  
  func testFetchCredentials_WhenCodeIsCachedButServiceThrowsError_ThenReturnError() async {
    // Given
    let expectedAuthCode = "12345"
    let mockAuthService = await TestConstants.getMockAuthorizedService()
    
    stub(rqesController) { mock in
      when(mock.authorizeService(any())).thenReturn(
        mockAuthService
      )
    }
    
    stub(rqesController) { mock in
      when(mock.getCredentialsList()).thenThrow(EudiRQESUiError.unableToFetchCredentials)
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: expectedAuthCode)
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      let _ = try await interactor.fetchCredentials().get()
      XCTFail("Error should be thrown here")
    }
    catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToFetchCredentials.localizedDescription)
    }
  }
  
  func testFetchCredentials_WhenTheListFailedAfterTheAuthorization_ThenRetryDoesNotAuthorizeAgain() async throws {
    // Given
    let mockAuthService = await TestConstants.getMockAuthorizedService()
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()

    stub(rqesController) { mock in
      when(mock.authorizeService(any())).thenReturn(mockAuthService)
      when(mock.getCredentialsList())
        .thenThrow(EudiRQESUiError.unableToFetchCredentials)
        .thenReturn([expectedCredentialInfo])
    }

    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: "12345")
    )

    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let firstResult = try await interactor.fetchCredentials()
    let secondResult = try await interactor.fetchCredentials()

    // Then
    XCTAssertThrowsError(try firstResult.get())
    XCTAssertEqual(try secondResult.get().count, 1)
    verify(rqesController, times(1)).authorizeService(any())
    verify(rqesController, times(2)).getCredentialsList()
  }

  func testFetchCredentials_WhenTheQtspHadNoCertificate_ThenRetryAsksForThemAgain() async throws {
    // Given
    let mockAuthService = await TestConstants.getMockAuthorizedService()
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()

    stub(rqesController) { mock in
      when(mock.authorizeService(any())).thenReturn(mockAuthService)
      when(mock.getCredentialsList())
        .thenReturn([])
        .thenReturn([expectedCredentialInfo])
    }

    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: "12345")
    )

    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let firstResult = try await interactor.fetchCredentials()
    let secondResult = try await interactor.fetchCredentials()

    // Then
    XCTAssertEqual(try firstResult.get().count, 0)
    XCTAssertEqual(try secondResult.get().count, 1)
    verify(rqesController, times(1)).authorizeService(any())
  }

  func testFetchCredentials_WhenTheAuthorizationFailed_ThenRetryAuthorizesAgain() async throws {
    // Given
    let mockAuthService = await TestConstants.getMockAuthorizedService()

    stub(rqesController) { mock in
      when(mock.authorizeService(any()))
        .thenThrow(EudiRQESUiError.unableToFetchCredentials)
        .thenReturn(mockAuthService)
      when(mock.getCredentialsList()).thenReturn([])
    }

    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: "12345")
    )

    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let firstResult = try await interactor.fetchCredentials()
    let secondResult = try await interactor.fetchCredentials()

    // Then
    XCTAssertThrowsError(try firstResult.get())
    XCTAssertNoThrow(try secondResult.get())
    verify(rqesController, times(2)).authorizeService(any())
  }

  func testFetchCredentials_WhenCodeIsNotCached_ThenReturnError() async {
    // When
    do {
      let _ = try await interactor.fetchCredentials().get()
      XCTFail("Error should be thrown here")
    }
    catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToFetchCredentials.localizedDescription)
    }
  }

  func testFetchCredentials_WhenCredentialInfoAlreadyCached_ThenReturnsCachedSuccess() async throws {
    // Given
    let expectedCredentialInfo = try await TestConstants.getCredentialInfo()
    let expectedCredentials = [expectedCredentialInfo]

    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(credentialCertificate: expectedCredentials)
    )

    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let credentials = try await interactor.fetchCredentials().get()

    // Then
    XCTAssertEqual(credentials.count, expectedCredentials.count)
    verify(rqesController, never()).authorizeService(any())
    verify(rqesController, never()).getCredentialsList()
  }
  
  func testUpdateQTSP_WhenValuePassed_ThenVerifyCachedSelectedQtsp() async {
    // Given
    let expected = TestConstants.mockQtspData
    
    // When
    await interactor.updateQTSP(expected)
    
    // Then
    let stored = await eudiRQESUi.getSessionData().qtsp
    XCTAssertEqual(expected, stored)
  }
  
  func testUpdateQtsp_WhenTheChoiceIsTakenBack_ThenTheSessionHasNone() async {
    // Given
    await interactor.updateQTSP(TestConstants.mockQtspData)

    // When
    await interactor.updateQTSP(nil)

    // Then
    let stored = await eudiRQESUi.getSessionData().qtsp
    XCTAssertNil(stored)
  }

  func testCancelAuthorization_WhenItWaitsForTheBrowser_ThenALateRedirectIsIgnored() async throws {
    // Given
    let sessionId = await eudiRQESUi.getSessionData().id
    try await eudiRQESUi.waitForCallback(
      of: XCTUnwrap(URL(string: "https://example.com?state=own")),
      sessionId: sessionId
    )

    // When
    await interactor.cancelAuthorization()

    // Then
    let isWaitingForCallback = await eudiRQESUi.getSessionData().isWaitingForCallback
    XCTAssertFalse(isWaitingForCallback)
  }

  func testSaveCertificate_WhenValuePassed_ThenVerifyCachedCertificate() async throws {
    // Given
    let expected = try await TestConstants.getCredentialInfo()
    
    // When
    await interactor.saveCertificate(expected)
    
    // Then
    let stored = await eudiRQESUi.getSessionData().certificate
    XCTAssertNotNil(stored)
  }
  
  func testOpenAuthrorizationURL_WhenAuthUrlReturnFromService_ThenVerifyUrl() async throws {
    // Given
    let expectedUrl = try XCTUnwrap(URL(string: "https://qtsp.test/authorize?client_id=a&state=b"))
    
    stub(rqesController) { mock in
      when(mock.getServiceAuthorizationUrl()).thenReturn(
        expectedUrl
      )
    }
    
    // When
    let result = try await interactor.openAuthrorizationURL()
    
    // Then
    XCTAssertEqual(result, expectedUrl)
    let session = await eudiRQESUi.getSessionData()
    XCTAssertTrue(session.isWaitingForCallback)
    XCTAssertEqual(session.authorizationState, "b")
  }
  
  func testOpenCredentialAuthrorizationURL_WhenSessionIsCachedAndValid_ThenReturnValidUrl() async throws {
    // Given
    let mockCredentialInfo = try await TestConstants.getCredentialInfo()
    let expectedUrl = try XCTUnwrap(URL(string: "https://qtsp.test/authorize?client_id=a&state=b"))
    
    stub(rqesController) { mock in
      when(mock.getCredentialAuthorizationUrl(credentialInfo: any(), documents: any())).thenReturn(expectedUrl)
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(
        document: TestConstants.mockDocumentData,
        certificate: mockCredentialInfo
      )
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    let result = try await interactor.openCredentialAuthrorizationURL()
    
    // Then
    XCTAssertEqual(result, expectedUrl)
    let session = await eudiRQESUi.getSessionData()
    XCTAssertTrue(session.isWaitingForCallback)
    XCTAssertEqual(session.authorizationState, "b")
  }
  
  func testOpenCredentialAuthrorizationURL_WhenSessionIsCachedButCertificateIsNil_ThenThrowError() async {
    // When
    do {
      let _ = try await interactor.openCredentialAuthrorizationURL()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.noDocumentProvided.localizedDescription)
    }
    
  }
  
  func testOpenCredentialAuthrorizationURL_WhenSessionIsCachedAndValidButServiceReturnsError_ThenThrowError() async throws {
    // Given
    let mockCredentialInfo = try await TestConstants.getCredentialInfo()
    
    stub(rqesController) { mock in
      when(mock.getCredentialAuthorizationUrl(credentialInfo: any(), documents: any())).thenThrow(EudiRQESUiError.unableToFetchCredentials)
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(
        document: TestConstants.mockDocumentData,
        certificate: mockCredentialInfo
      )
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      let _ = try await interactor.openCredentialAuthrorizationURL()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToFetchCredentials.localizedDescription)
    }
    
  }
  
  func testSignDocument_WhenSessionIsValidAndAuthCodeExists_ThenReturnSignedDocument() async throws {
    // Given
    let expectedAuthCode = "12345"
    let signedUrl = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data("signed".utf8).write(to: signedUrl)
    
    stub(rqesController) { mock in
      when(mock.authorizeCredential(any())).thenReturn(StubRQESServiceCredentialAuthorized())
      when(mock.signDocuments()).thenReturn(
        [
          .init(id: "id", fileURL: signedUrl),
          .init(id: "id2", fileURL: signedUrl)
        ]
      )
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(document: TestConstants.mockDocumentData, code: expectedAuthCode)
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    let result = try await interactor.signDocument()
    
    // Then
    let fileURL = try XCTUnwrap(result?.fileURL)
    XCTAssertEqual(result?.id, "id")
    XCTAssertEqual(fileURL.lastPathComponent, "signed_test.pdf")
    XCTAssertEqual(try Data(contentsOf: fileURL), Data("signed".utf8))
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedUrl.path(percentEncoded: false)))
    let storedUrl = await eudiRQESUi.getSessionData().document?.uri
    XCTAssertEqual(storedUrl, fileURL)
  }
  
  func testSignDocument_WhenTheServiceReturnsNoDocument_ThenThrowsError() async throws {
    // Given
    stub(rqesController) { mock in
      when(mock.authorizeCredential(any())).thenReturn(StubRQESServiceCredentialAuthorized())
      when(mock.signDocuments()).thenReturn([])
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(document: TestConstants.mockDocumentData, code: "12345")
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      let _ = try await interactor.signDocument()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToSignHashDocument.localizedDescription)
    }
  }
  
  func testSignDocument_WhenTheSessionHasNoDocument_ThenThrowsErrorAndDoesNotSign() async {
    // Given
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(code: "12345")
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      let _ = try await interactor.signDocument()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.noDocumentProvided.localizedDescription)
    }
    verify(rqesController, never()).authorizeCredential(any())
    verify(rqesController, never()).signDocuments()
  }
  
  func testSignDocument_WhenTheSigningFailedAfterTheAuthorization_ThenRetryDoesNotAuthorizeAgain() async throws {
    // Given
    let signedUrl = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data("signed".utf8).write(to: signedUrl)

    stub(rqesController) { mock in
      when(mock.authorizeCredential(any())).thenReturn(StubRQESServiceCredentialAuthorized())
      when(mock.signDocuments())
        .thenThrow(EudiRQESUiError.unableToSignHashDocument)
        .thenReturn([.init(id: "id", fileURL: signedUrl)])
    }

    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(document: TestConstants.mockDocumentData, code: "12345")
    )

    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let firstResult = try? await interactor.signDocument()
    let secondResult = try await interactor.signDocument()

    // Then
    XCTAssertNil(firstResult)
    XCTAssertEqual(secondResult?.id, "id")
    verify(rqesController, times(1)).authorizeCredential(any())
    verify(rqesController, times(2)).signDocuments()
  }
  
  func testSignDocument_WhenSessionIsValidButAuthCodeDoesNotExists_ThenThrowError() async {
    // When
    do {
      let _ = try await interactor.signDocument()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToSignHashDocument.localizedDescription)
    }
  }
  
  func testSignDocument_WhenSessionIsValidAndAuthCodeExistsButServiceThrowsError_ThenThrowError() async throws {
    // Given
    let expectedAuthCode = "12345"
    
    
    stub(rqesController) { mock in
      when(mock.authorizeCredential(any())).thenReturn(StubRQESServiceCredentialAuthorized())
      when(mock.signDocuments()).thenThrow(EudiRQESUiError.unableToSignHashDocument)
    }
    
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(document: TestConstants.mockDocumentData, code: expectedAuthCode)
    )
    
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )
    
    // When
    do {
      let _ = try await interactor.signDocument()
      XCTFail("Error should be thrown here")
    } catch {
      // Then
      XCTAssertEqual(error.localizedDescription, EudiRQESUiError.unableToSignHashDocument.localizedDescription)
    }
  }

  func testFetchCredentials_WhenTheAuthorizationArrivesAfterTheSession_ThenTheNextOneIsNotAuthorized() async throws {
    // Given
    await makeLateInteractor()

    // When
    let result = try await interactor.fetchCredentials()

    // Then
    XCTAssertThrowsError(try result.get())
    let authorized = await eudiRQESUi.getRQESServiceAuthorized()
    XCTAssertNil(authorized)
  }

  func testFetchCredentials_WhenTheCertificatesArriveAfterTheSession_ThenTheNextOneHasNone() async throws {
    // Given
    await makeLateInteractor()
    try await eudiRQESUi.setRQESServiceAuthorized(
      TestConstants.getMockAuthorizedService(),
      sessionId: eudiRQESUi.getSessionData().id
    )

    // When
    let result = try await interactor.fetchCredentials()

    // Then
    XCTAssertThrowsError(try result.get())
    let credentials = await eudiRQESUi.getCredentialInfo()
    XCTAssertNil(credentials)
  }

  func testOpenAuthrorizationURL_WhenTheLinkArrivesAfterTheSession_ThenThrows() async {
    // Given
    await makeLateInteractor()

    // When
    let result = try? await interactor.openAuthrorizationURL()

    // Then
    XCTAssertNil(result)
    let isWaitingForCallback = await eudiRQESUi.getSessionData().isWaitingForCallback
    XCTAssertFalse(isWaitingForCallback)
  }

  func testOpenCredentialAuthrorizationURL_WhenTheLinkArrivesAfterTheSession_ThenThrows() async throws {
    // Given
    await makeLateInteractor()
    await eudiRQESUi.updateCertificate(with: try TestConstants.getCredentialInfo())

    // When
    let result = try? await interactor.openCredentialAuthrorizationURL()

    // Then
    XCTAssertNil(result)
    let isWaitingForCallback = await eudiRQESUi.getSessionData().isWaitingForCallback
    XCTAssertFalse(isWaitingForCallback)
  }

  func testSignDocument_WhenTheAuthorizationArrivesAfterTheSession_ThenTheNextOneIsNotAuthorized() async {
    // Given
    await makeLateInteractor()

    // When
    let result = try? await interactor.signDocument()

    // Then
    XCTAssertNil(result)
    let authorized = await eudiRQESUi.getRQESServiceCredentialAuthorized()
    XCTAssertNil(authorized)
  }

  func testSignDocument_WhenTheDocumentArrivesAfterTheSession_ThenDeletesItAndKeepsTheNextSession() async throws {
    // Given
    let signedUrl = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data("signed".utf8).write(to: signedUrl)
    await makeLateInteractor(signedDocuments: [.init(id: "id", fileURL: signedUrl)])
    try await eudiRQESUi.setRQESServiceCredentialAuthorized(
      StubRQESServiceCredentialAuthorized(),
      sessionId: eudiRQESUi.getSessionData().id
    )

    // When
    let result = try? await interactor.signDocument()

    // Then
    XCTAssertNil(result)
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedUrl.path(percentEncoded: false)))
    XCTAssertFalse(
      FileManager.default.fileExists(
        atPath: FileManager.default.signedDocumentsFolder.path(percentEncoded: false)
      )
    )
    let document = await eudiRQESUi.getSessionData().document
    XCTAssertEqual(document, StubLateRQESController.nextDocument)
  }

  func testSignDocument_WhenTheDocumentCannotBeKept_ThenDeletesIt() async throws {
    // Given
    let signedUrl = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data("signed".utf8).write(to: signedUrl)
    stub(rqesController) { mock in
      when(mock.authorizeCredential(any())).thenReturn(StubRQESServiceCredentialAuthorized())
      when(mock.signDocuments()).thenReturn([.init(id: "id", fileURL: signedUrl)])
    }
    eudiRQESUi = await .init(
      config: config,
      router: MockRouterGraph(),
      session: .init(
        document: .init(documentName: "missing-folder/a.pdf", uri: signedUrl),
        code: "12345"
      )
    )
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: rqesController
    )

    // When
    let result = try? await interactor.signDocument()

    // Then
    XCTAssertNil(result)
    XCTAssertFalse(FileManager.default.fileExists(atPath: signedUrl.path(percentEncoded: false)))
  }
}

private extension TestRQESInteractor {

  /// An interactor whose answers arrive when the next session has already started.
  func makeLateInteractor(signedDocuments: [Document] = []) async {
    let router = MockRouterGraph()
    let screen = await UIViewController()
    stub(router) { mock in
      when(mock.clear()).thenDoNothing()
      when(mock.nextView(for: any())).thenReturn(screen)
    }
    eudiRQESUi = await .init(
      config: config,
      router: router,
      session: .init(document: TestConstants.mockDocumentData, code: "12345")
    )
    interactor = RQESInteractorImpl(
      rqesUi: eudiRQESUi,
      rqesController: StubLateRQESController(
        rqesUi: eudiRQESUi,
        signedDocuments: signedDocuments
      )
    )
  }
}

/// Answers only after the session has ended and the next one has started.
private struct StubLateRQESController: RQESController {

  static let nextDocument = DocumentData(
    documentName: "next.pdf",
    uri: URL(filePath: "/next.pdf")
  )

  let rqesUi: EudiRQESUi
  let signedDocuments: [Document]

  func getServiceAuthorizationUrl() async throws -> URL {
    try await startNextSession()
    return URL(filePath: "/")
  }

  func authorizeService(_ authorizationCode: String) async throws -> RQESServiceAuthorized {
    try await startNextSession()
    return await TestConstants.getMockAuthorizedService()
  }

  func authorizeCredential(
    _ authorizationCode: String
  ) async throws -> any RQESServiceCredentialAuthorizedProtocol & Sendable {
    try await startNextSession()
    return StubRQESServiceCredentialAuthorized()
  }

  func signDocuments() async throws -> [Document] {
    try await startNextSession()
    return signedDocuments
  }

  func getCredentialsList() async throws -> [CredentialInfo] {
    try await startNextSession()
    return [try await TestConstants.getCredentialInfo()]
  }

  func getCredentialAuthorizationUrl(credentialInfo: CredentialInfo, documents: [Document]) async throws -> URL {
    try await startNextSession()
    return URL(filePath: "/")
  }

  /// Only the first answer starts the next session, so that a later one does not hide what it left.
  private func startNextSession() async throws {
    guard await rqesUi.getSessionData().document != Self.nextDocument else {
      return
    }
    await rqesUi.reset()
    try await rqesUi.initiate(on: UIViewController(), fileUrl: Self.nextDocument.uri)
  }
}
