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
import RqesKit
import Foundation

protocol RQESController: Sendable {
  func getServiceAuthorizationUrl() async throws -> URL
  func authorizeService(_ authorizationCode: String) async throws -> RQESServiceAuthorized
  func authorizeCredential(
    _ authorizationCode: String
  ) async throws -> any RQESServiceCredentialAuthorizedProtocol & Sendable
  func signDocuments() async throws -> [Document]
  func getCredentialsList() async throws -> [CredentialInfo]
  func getCredentialAuthorizationUrl(credentialInfo: CredentialInfo, documents: [Document]) async throws -> URL
}

final class RQESControllerImpl: RQESController {
  
  private let rqesUi: EudiRQESUi
  private let logController: LogController
  
  init(rqesUi: EudiRQESUi, logController: LogController) {
    self.rqesUi = rqesUi
    self.logController = logController
  }
  
  func getServiceAuthorizationUrl() async throws -> URL {
    try await logErrors {
      try await requireService().getServiceAuthorizationUrl()
    }
  }
  
  func authorizeService(_ authorizationCode: String) async throws -> RQESServiceAuthorized {
    try await logErrors {
      try await requireService().authorizeService(authorizationCode: authorizationCode)
    }
  }
  
  func authorizeCredential(
    _ authorizationCode: String
  ) async throws -> any RQESServiceCredentialAuthorizedProtocol & Sendable {
    try await logErrors {
      try await requireAuthorizedService().authorizeCredential(authorizationCode: authorizationCode)
    }
  }
  
  func signDocuments() async throws -> [Document] {
    try await logErrors {
      try await requireAuthorizedCredential().signDocuments(signAlgorithmOID: nil)
    }
  }
  
  func getCredentialsList() async throws -> [CredentialInfo] {
    try await logErrors {
      try await requireAuthorizedService().getCredentialsList()
    }
  }
  
  func getCredentialAuthorizationUrl(credentialInfo: CredentialInfo, documents: [Document]) async throws -> URL {
    try await logErrors {
      try await requireAuthorizedService().getCredentialAuthorizationUrl(
        credentialInfo: credentialInfo,
        documents: documents
      )
    }
  }
}

private extension RQESControllerImpl {
  
  func requireService() async throws -> RQESService {
    guard let service = await self.rqesUi.getRQESService() else {
      throw EudiRQESUiError.noRQESServiceProvided
    }
    return service
  }
  
  func requireAuthorizedService() async throws -> RQESServiceAuthorized {
    guard let service = await self.rqesUi.getRQESServiceAuthorized() else {
      throw EudiRQESUiError.noRQESServiceProvided
    }
    return service
  }
  
  func requireAuthorizedCredential() async throws -> any RQESServiceCredentialAuthorizedProtocol & Sendable {
    guard let credential = await self.rqesUi.getRQESServiceCredentialAuthorized() else {
      throw EudiRQESUiError.noRQESServiceProvided
    }
    return credential
  }
  
  /// Logs the error of a step, because the screens show only a general message for it.
  func logErrors<T>(of step: () async throws -> T) async throws -> T {
    do {
      return try await step()
    } catch {
      logController.log(error)
      throw error
    }
  }
}
