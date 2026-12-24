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
@testable import EudiRQESUi

final class TestCredentialDataUIModel: XCTestCase {

  func testToUi_WhenTheCertificateHasADescription_ThenItIsTheName() async throws {
    // Given
    let credential = try await TestConstants.getCredentialInfo(description: "Signing certificate")

    // When
    let result = credential.toUi()

    // Then
    XCTAssertEqual(result, .init(id: credential.credentialID, name: .custom("Signing certificate")))
  }

  func testToUi_WhenTheCertificateHasNoDescription_ThenTheHostCanTranslateTheName() async throws {
    // Given
    let credentials = [
      try await TestConstants.getCredentialInfo(),
      try await TestConstants.getCredentialInfo(description: "")
    ]

    // When
    let result = credentials.map { $0.toUi().name }

    // Then
    XCTAssertEqual(result, [.certificate, .certificate])
  }
}
