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
import Foundation
import RqesKit
import MdocDataModel18013

protocol RQESInteractor: Sendable {
  func signDocument() async throws -> Document?
  func getSession() async -> SessionData?
  func getQTSps() async -> [QTSPData]
  func fetchCredentials() async throws -> Result<[CredentialInfo], any Error>
  func updateQTSP(_ qtsp: QTSPData?) async
  func createRQESService(_ qtsp: QTSPData) async throws
  func saveCertificate(_ certificate: CredentialInfo) async
  func openAuthrorizationURL() async throws -> URL
  func openCredentialAuthrorizationURL() async throws -> URL
  func cancelAuthorization() async
}

final actor RQESInteractorImpl: RQESInteractor {
  
  private let rqesUi: EudiRQESUi
  private let rqesController: RQESController
  
  init(rqesUi: EudiRQESUi, rqesController: RQESController) {
    self.rqesUi = rqesUi
    self.rqesController = rqesController
  }
  
  func createRQESService(_ qtsp: QTSPData) async throws {
    guard
      let fileExtension = await getSession()?.document?.uri.pathExtension,
      fileExtension.isEmpty == false
    else {
      throw EudiRQESUiError.noDocumentProvided
    }
    await self.rqesUi.setRQESService(
      .init(
        clientConfig: .init(
          OAuth2Client: CSCClientConfig.OAuth2Client(
            clientId: qtsp.clientId,
            clientSecret: qtsp.clientSecret
          ),
          authFlowRedirectionURI: qtsp.authFlowRedirectionURI,
          rsspId: qtsp.rsspId,
          tsaUrl: qtsp.tsaUrl,
          includeRevocationInfo: qtsp.includeRevocationInfo
        ),
        defaultHashAlgorithmOID: qtsp.hashAlgorithm,
        fileExtension: ".\(fileExtension)",
        transactionLogger: EudiRQESUi.requireConfig().transactionLogger,
        signingServiceName: .init(content: qtsp.name)
      )
    )
  }
  
  /// Signs the document. The authorization is kept for the session, because the QTSP accepts the
  /// authorization code only once: when the signing fails, the user can try again with it.
  func signDocument() async throws -> Document? {
    let session = await self.rqesUi.getSessionData()
    guard let authorizationCode = session.code else {
      throw EudiRQESUiError.unableToSignHashDocument
    }
    guard let documentName = session.document?.documentName else {
      throw EudiRQESUiError.noDocumentProvided
    }
    if await self.rqesUi.getRQESServiceCredentialAuthorized() == nil {
      let authorized = try await rqesController.authorizeCredential(authorizationCode)
      try await self.rqesUi.setRQESServiceCredentialAuthorized(authorized, sessionId: session.id)
    }
    guard let signedDocument = try await rqesController.signDocuments().first else {
      throw EudiRQESUiError.unableToSignHashDocument
    }
    return try await self.rqesUi.keepSignedDocument(
      signedDocument,
      documentName: documentName,
      sessionId: session.id
    )
  }
  
  func getSession() async -> SessionData? {
    await self.rqesUi.getSessionData()
  }
  
  func updateQTSP(_ qtsp: QTSPData?) async {
    await self.rqesUi.updateQTSP(with: qtsp)
  }
  
  func getQTSps() async -> [QTSPData] {
    guard let rssp = try? await rqesUi.getRssps() else {
      return []
    }
    return rssp
  }
  
  func openAuthrorizationURL() async throws -> URL {
    let session = await self.rqesUi.getSessionData()
    let authorizationUrl = try await rqesController.getServiceAuthorizationUrl()
    try await self.rqesUi.waitForCallback(of: authorizationUrl, sessionId: session.id)
    return authorizationUrl
  }
  
  func openCredentialAuthrorizationURL() async throws -> URL {
    let session = await self.rqesUi.getSessionData()
    if let uri = session.document?.uri,
       let certificate = session.certificate {
      
      let unsignedDocuments = [
        Document(
          id: UUID().uuidString,
          fileURL: uri
        )
      ]
      
      let credentialAuthorizationUrl = try await rqesController.getCredentialAuthorizationUrl(
        credentialInfo: certificate,
        documents: unsignedDocuments
      )
      try await self.rqesUi.waitForCallback(of: credentialAuthorizationUrl, sessionId: session.id)
      return credentialAuthorizationUrl
      
    } else {
      throw EudiRQESUiError.noDocumentProvided
    }
  }
  
  func cancelAuthorization() async {
    await self.rqesUi.stopWaitingForCallback()
  }

  /// Fetches the certificates of the user. The authorization is kept for the session, because the
  /// QTSP accepts the authorization code only once: when the certificates cannot be fetched, or the
  /// QTSP has none yet, the user can try again with it.
  func fetchCredentials() async throws -> Result<[CredentialInfo], any Error> {
    
    if let credentials = await self.rqesUi.getCredentialInfo(), !credentials.isEmpty {
      return .success(credentials)
    }
    
    let session = await self.rqesUi.getSessionData()
    if let authorizationCode = session.code {
      do {
        if await self.rqesUi.getRQESServiceAuthorized() == nil {
          let rQESServiceAuthorized = try await rqesController.authorizeService(authorizationCode)
          try await self.rqesUi.setRQESServiceAuthorized(rQESServiceAuthorized, sessionId: session.id)
        }
        let credentials = try await rqesController.getCredentialsList()
        try await self.rqesUi.updateCredentialInfo(with: credentials, sessionId: session.id)
        return .success(credentials)
      } catch {
        return .failure(error)
      }
    } else {
      return .failure(EudiRQESUiError.unableToFetchCredentials)
    }
  }
  
  func saveCertificate(_ certificate: CredentialInfo) async {
    await self.rqesUi.updateCertificate(with: certificate)
  }
}
