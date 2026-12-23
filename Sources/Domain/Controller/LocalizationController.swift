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
import SwiftUI

protocol LocalizationController: Sendable {
  func get(with key: LocalizableKey, args: [String]) -> String
  func get(with key: LocalizableKey, args: [String]) -> LocalizedStringKey
  func get(with key: LocalizableKey) -> String
}

final class LocalizationControllerImpl: LocalizationController {

  private let config: any EudiRQESUiConfig
  private let locale: Locale

  init(
    config: any EudiRQESUiConfig,
    locale: Locale
  ) {
    self.config = config
    self.locale = locale
  }

  func get(with key: LocalizableKey, args: [String]) -> String {
    guard let translation = getTranslation(for: key) else {
      return key.defaultTranslation(args: args)
    }
    return translation.format(arguments: args)
  }

  func get(with key: LocalizableKey, args: [String]) -> LocalizedStringKey {
    return self.get(with: key, args: args).toLocalizedStringKey
  }

  func get(with key: LocalizableKey) -> String {
    get(with: key, args: [])
  }
}

private extension LocalizationControllerImpl {

  /// The translation for the language and region of the user, for example `de_AT`, or else the one
  /// for the language alone, `de`.
  func getTranslation(for key: LocalizableKey) -> String? {
    let translations = config.translations
    if let translation = translations[locale.identifier]?[key] {
      return translation
    }
    guard let language = locale.language.languageCode?.identifier else {
      return nil
    }
    return translations[language]?[key]
  }
}

private struct LocalizationControllerKey: EnvironmentKey {
  static var defaultValue: LocalizationController {
    if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
      return PreviewLocalizationController()
    } else {
      return LocalizationControllerImpl(
        config: EudiRQESUi.requireConfig(),
        locale: Locale.current
      )
    }
  }
}


extension EnvironmentValues {
  var localizationController: LocalizationController {
    get { self[LocalizationControllerKey.self] }
    set { self[LocalizationControllerKey.self] = newValue }
  }
}

final class PreviewLocalizationController: LocalizationController {
  func get(with key: LocalizableKey, args: [String]) -> String {
    key.defaultTranslation(args: args)
  }
  func get(with key: LocalizableKey, args: [String]) -> LocalizedStringKey { LocalizedStringKey("Mocked Translation") }
  func get(with key: LocalizableKey) -> String {
    key.defaultTranslation(args: [])
  }
}
