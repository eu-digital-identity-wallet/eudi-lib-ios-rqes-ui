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

@Copyable
struct SessionData {
  /// Tells this signing session from the next one.
  let id: UUID
  let document: DocumentData?
  let qtsp: QTSPData?
  let certificate: CredentialInfo?
  let code: String?
  let credentialCertificate: [CredentialInfo]?
  /// The `state` of the authorization request that is open in the browser.
  let authorizationState: String?
  /// Whether the browser is open and its answer has not arrived yet.
  let isWaitingForCallback: Bool

  init(
    id: UUID = UUID(),
    document: DocumentData? = nil,
    qtsp: QTSPData? = nil,
    certificate: CredentialInfo? = nil,
    code: String? = nil,
    credentialCertificate: [CredentialInfo]? = nil,
    authorizationState: String? = nil,
    isWaitingForCallback: Bool = false
  ) {
    self.id = id
    self.document = document
    self.qtsp = qtsp
    self.certificate = certificate
    self.code = code
    self.credentialCertificate = credentialCertificate
    self.authorizationState = authorizationState
    self.isWaitingForCallback = isWaitingForCallback
  }
}
