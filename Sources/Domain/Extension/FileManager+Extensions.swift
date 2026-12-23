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

extension FileManager {

  /// The folder with the signed document of the session.
  var signedDocumentsFolder: URL {
    temporaryDirectory.appending(path: "rqes_ui", directoryHint: .isDirectory)
  }

  /// Moves the signed document to the folder of the session and names it after the document that
  /// was signed, because the user sees this name when they share it. A name that would get too long
  /// for the file system stays as it is.
  func keepSignedDocument(at url: URL, documentName: String) throws -> URL {
    let signedName = "signed_\(documentName)"
    let destination = signedDocumentsFolder.appending(
      path: signedName.utf8.count > Int(NAME_MAX) ? documentName : signedName,
      directoryHint: .notDirectory
    )
    deleteSignedDocuments()
    try createDirectory(at: signedDocumentsFolder, withIntermediateDirectories: true)
    try moveItem(at: url, to: destination)
    return destination
  }

  /// Deletes the signed document of the session. Nothing happens if there is none.
  func deleteSignedDocuments() {
    try? removeItem(at: signedDocumentsFolder)
  }
}
