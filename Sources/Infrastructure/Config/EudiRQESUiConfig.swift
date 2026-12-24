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

public protocol EudiRQESUiConfig: Sendable {

  /// Remote signing service provider list
  var rssps : [QTSPData] { get }

  /// Translations per locale (for example "de_AT") or language ("de")
  var translations: [String: [LocalizableKey: String]] { get }

  /// Set SDK Theme
  var theme: ThemeProtocol { get }

  /// Prints the errors of the signing service to the console. They can contain the answer of the
  /// service, also a token, so keep it off in release builds.
  var printLogs: Bool { get }

  /// Receives one signing transaction entry per document for each signing attempt.
  /// Entries are stored or updated by `transactionIdentifier`. Logger errors do not affect signing.
  var transactionLogger: (any TransactionLogger)? { get }
}

extension EudiRQESUiConfig {
  
  public var translations: [String: [LocalizableKey: String]] {
    [:]
  }

  public var printLogs: Bool {
    false
  }

  public var transactionLogger: (any TransactionLogger)? {
    nil
  }

  public var theme: ThemeProtocol {
    AppTheme()
  }
}
