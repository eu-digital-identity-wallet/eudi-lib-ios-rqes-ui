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

final class TestFileManagerExtensions: XCTestCase {

  private let fileManager = FileManager.default

  override func setUp() {
    fileManager.deleteSignedDocuments()
  }

  override func tearDown() {
    fileManager.deleteSignedDocuments()
  }

  func testKeepSignedDocument_WhenTheFileExists_ThenMovesItAndNamesItAfterTheDocument() throws {
    // Given
    let file = try makeTemporaryFile(content: "signed")

    // When
    let result = try fileManager.keepSignedDocument(at: file, documentName: "My contract.pdf")

    // Then
    XCTAssertEqual(result.lastPathComponent, "signed_My contract.pdf")
    XCTAssertEqual(try String(contentsOf: result, encoding: .utf8), "signed")
    XCTAssertFalse(fileManager.fileExists(atPath: file.path(percentEncoded: false)))
  }

  func testKeepSignedDocument_WhenAnEarlierOneExists_ThenOnlyTheNewOneIsLeft() throws {
    // Given
    let first = try makeTemporaryFile(content: "first")
    let second = try makeTemporaryFile(content: "second")
    _ = try fileManager.keepSignedDocument(at: first, documentName: "a.pdf")

    // When
    let result = try fileManager.keepSignedDocument(at: second, documentName: "b.pdf")

    // Then
    XCTAssertEqual(
      try fileManager.contentsOfDirectory(atPath: fileManager.signedDocumentsFolder.path(percentEncoded: false)),
      ["signed_b.pdf"]
    )
    XCTAssertEqual(try String(contentsOf: result, encoding: .utf8), "second")
  }

  func testKeepSignedDocument_WhenTheNameIsAsLongAsAllowed_ThenKeepsTheName() throws {
    // Given
    let file = try makeTemporaryFile(content: "signed")
    let documentName = String(repeating: "a", count: Int(NAME_MAX) - 4) + ".pdf"

    // When
    let result = try fileManager.keepSignedDocument(at: file, documentName: documentName)

    // Then
    XCTAssertEqual(result.lastPathComponent, documentName)
    XCTAssertTrue(fileManager.fileExists(atPath: result.path(percentEncoded: false)))
  }

  func testDeleteSignedDocuments_WhenThereIsOne_ThenDeletesTheFolder() throws {
    // Given
    let file = try makeTemporaryFile(content: "signed")
    _ = try fileManager.keepSignedDocument(at: file, documentName: "a.pdf")

    // When
    fileManager.deleteSignedDocuments()

    // Then
    XCTAssertFalse(fileManager.fileExists(atPath: fileManager.signedDocumentsFolder.path(percentEncoded: false)))
  }
}

private extension TestFileManagerExtensions {

  func makeTemporaryFile(content: String) throws -> URL {
    let url = fileManager.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data(content.utf8).write(to: url)
    return url
  }
}
