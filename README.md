# EUDI Remote Qualified Electronic Signature (RQES) UI library for iOS

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)
[![Swift](https://img.shields.io/badge/Swift-6.2-F05138.svg?logo=swift)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-enabled-007AFF.svg?logo=swift)](https://developer.apple.com/xcode/swiftui/)
[![iOS](https://img.shields.io/badge/iOS-17%2B-000000.svg?logo=apple)](https://developer.apple.com/ios/)
[![SonarCloud](https://img.shields.io/badge/SonarCloud-enabled-F3702A.svg?logo=sonarcloud)](https://sonarcloud.io)
[![Dependency Check](https://img.shields.io/badge/Dependency--Check-enabled-005A9C.svg)](https://owasp.org/www-project-dependency-check/)
[![Gitleaks](https://img.shields.io/badge/Gitleaks-enabled-orange.svg)](https://github.com/gitleaks/gitleaks)

:heavy_exclamation_mark: **Important!** Before you proceed, please read
the [EUDI Wallet Reference Implementation project description](https://github.com/eu-digital-identity-wallet/.github/blob/main/profile/reference-implementation.md)

----

## Table of contents

* [Overview](#overview)
  * [What the SDK shows the user](#what-the-sdk-shows-the-user)
  * [High-level flow](#high-level-flow)
* [Requirements](#requirements)
* [Installation](#installation)
* [How to use](#how-to-use)
  * [Quick start](#quick-start)
  * [1. Configuration](#1-configuration)
    * [QTSPData fields](#qtspdata-fields)
    * [Signature level](#signature-level)
    * [Optional transaction log](#optional-transaction-log)
  * [2. Setup](#2-setup)
  * [3. Deep link registration](#3-deep-link-registration)
  * [4. Handling the callback](#4-handling-the-callback)
  * [5. Initialization](#5-initialization)
  * [6. Ending a session](#6-ending-a-session)
* [Theming and rebranding](#theming-and-rebranding)
  * [Colors and typography](#colors-and-typography)
  * [Logos and images](#logos-and-images)
  * [Text and labels](#text-and-labels)
* [Error handling](#error-handling)
* [How to contribute](#how-to-contribute)
* [License](#license)

## Overview

This package provides core and UI functionality for the EUDI Wallet, focused on the
**Remote Qualified Electronic Signature (RQES)** service. RQES allows users to sign
documents using a qualified certificate held remotely by a Qualified Trust Service
Provider (QTSP).

Your app selects a local document (PDF) and asks the SDK to sign it. The SDK ships
ready-made SwiftUI screens and handles the authorization, the signing, and the sharing of
the signed document.

You configure the SDK at compile time via the `EudiRQESUiConfig` protocol and drive it at
runtime through the `EudiRQESUi` actor.

### What the SDK shows the user

- **Options selection screen** — pick the QTSP and the signing certificate.
- **View document screen** — preview the original or signed PDF.
- **Success screen** — confirm the signed document and share it.

### High-level flow

```mermaid
sequenceDiagram
    participant App as Your app
    participant SDK as EudiRQESUi
    participant Browser as System browser
    participant QTSP

    App->>SDK: init(config)
    App->>SDK: initiate(container, fileUrl)
    SDK-->>App: presents the signing UI
    SDK->>Browser: opens the service authorization URL
    Browser->>QTSP: user authenticates
    QTSP-->>App: deep link with code and state (via browser redirect)
    App->>SDK: resume(container, authorizationCode, authorizationState)
    SDK-->>App: user selects the signing certificate
    SDK->>Browser: opens the credential authorization URL
    Browser->>QTSP: user approves the signature
    QTSP-->>App: deep link with a new code and state
    App->>SDK: resume(container, authorizationCode, authorizationState)
    SDK->>QTSP: sign document
    QTSP-->>SDK: signed document
    SDK-->>App: Success screen
```

## Requirements

- iOS 17 or higher

## Installation

The library is distributed with Swift Package Manager. In Xcode, go to
`File -> Add Package Dependencies...` and enter
`https://github.com/eu-digital-identity-wallet/eudi-lib-ios-rqes-ui.git`.

You can also add it to your `Package.swift`. Replace `LATEST_RELEASE` with the latest version from the
[GitHub releases](https://github.com/eu-digital-identity-wallet/eudi-lib-ios-rqes-ui/releases) page:

```swift
dependencies: [
  .package(url: "https://github.com/eu-digital-identity-wallet/eudi-lib-ios-rqes-ui.git", from: "LATEST_RELEASE")
],
targets: [
  .target(
    name: "YourTarget",
    dependencies: [
      .product(
        name: "EudiRQESUi",
        package: "eudi-lib-ios-rqes-ui"
      )
    ]
  )
]
```

## How to use

### Quick start

1. Add the [package](#installation).
2. Implement `EudiRQESUiConfig` with the data that your QTSP gave you ([section 1](#1-configuration)).
3. Create the SDK with it when your app starts ([section 2](#2-setup)).
4. Register the callback link of the QTSP and pass its `code` and `state` to `resume`
   ([sections 3](#3-deep-link-registration) and [4](#4-handling-the-callback)).
5. Call `initiate` with the PDF to sign ([section 5](#5-initialization)).

### 1. Configuration

Implement `EudiRQESUiConfig` to supply runtime configuration to the SDK.

| Property            | Required | Default                             | Purpose                                                                                                                                             |
|---------------------|----------|-------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| `rssps`             | Yes      | —                                   | List of Qualified Trust Service Providers the user can pick from.                                                                                   |
| `translations`      | No       | English defaults built into the SDK | Override the texts (see [Text and labels](#text-and-labels)).                                                                                       |
| `theme`             | No       | Built-in light/dark theme           | Customize colors and typography (see [Theming](#theming-and-rebranding)).                                                                           |
| `printLogs`         | No       | `false`                             | Print the errors of the signing service to the console. They can contain the answer of the service, also a token, so keep it off in release builds. |
| `transactionLogger` | No       | `nil`                               | Receive signing results (see [Optional transaction log](#optional-transaction-log)).                                                                |

Example:

```swift
import EudiRQESUi

final class RQESConfigImpl: EudiRQESUiConfig {

  var rssps: [QTSPData] {
    [
      .init(
        // Human-readable name shown in the QTSP picker.
        name: "Wallet-Centric",
        // QTSP CSC v2 endpoint.
        rsspId: "https://walletcentric.signer.eudiw.dev/csc/v2",
        // Not used at the moment (see Signature level).
        tsaUrl: nil,
        // OAuth2 client credentials issued by the QTSP.
        clientId: "your_client_id",
        clientSecret: "your_client_secret",
        // Deep link the QTSP redirects to after authorization.
        // Must match the URL scheme of your app (see section 3).
        authFlowRedirectionURI: "rqes://oauth/callback",
        // Algorithm used to hash the document before signing.
        hashAlgorithm: .SHA256,
        // Not used at the moment (see Signature level).
        includeRevocationInfo: false
      )
    ]
  }

  var printLogs: Bool {
    #if DEBUG
    true
    #else
    false
    #endif
  }
}
```

You can supply multiple `QTSPData` entries; the user selects one in the options screen.

#### QTSPData fields

All fields are required.

| Property                 | Purpose                                                                                                        |
|--------------------------|----------------------------------------------------------------------------------------------------------------|
| `name`                   | Human-readable name shown in the QTSP picker.                                                                  |
| `rsspId`                 | QTSP CSC v2 endpoint.                                                                                          |
| `tsaUrl`                 | Timestamp Authority URL, or `nil`. Not used at the moment (see [Signature level](#signature-level)).           |
| `clientId`               | OAuth2 client id issued by the QTSP.                                                                           |
| `clientSecret`           | OAuth2 client secret issued by the QTSP.                                                                       |
| `authFlowRedirectionURI` | Deep link the QTSP redirects to after authorization (see [section 3](#3-deep-link-registration)).              |
| `hashAlgorithm`          | Algorithm used to hash the document before signing.                                                            |
| `includeRevocationInfo`  | Not used at the moment (see [Signature level](#signature-level)).                                              |

> **The client secret is not a secret.** Anyone can read a value that is shipped inside an app.
> Do not put a confidential `clientSecret` here: agree with the QTSP on a client whose secret may
> be public.

#### Signature level

The SDK signs at the basic level, `ADES_B_B`: the signature contains the signing certificate, but no
timestamp and no revocation information. The underlying `RqesKit` library sets this level, so `tsaUrl`
and `includeRevocationInfo` have no effect at the moment.

#### Optional transaction log

`TransactionLogger` comes from `MdocDataModel18013`. When set, the SDK records one
`TransactionEntry.signingSealing` entry per document for each signing attempt, completed or
failed, through the underlying `RqesKit` service. The entry's
`interactingPartyName` is the `name` of the selected `QTSPData`. Store or update entries
by `transactionIdentifier`; logger errors never affect signing.

### 2. Setup

Create the SDK once with your configuration, typically when your app starts:

```swift
import EudiRQESUi
import SwiftUI

@main
struct YourApp: App {

  init() {
    EudiRQESUi(config: RQESConfigImpl())
  }

  var body: some Scene {
    WindowGroup {
      RootView()
    }
  }
}
```

`try EudiRQESUi.instance()` then returns it anywhere in your app, and throws if the SDK has not been
created.

### 3. Deep link registration

The SDK relies on the system browser for the authorization. Register the scheme of the
`authFlowRedirectionURI` in the `Info.plist` of your app, so that the QTSP can return to it. For
`rqes://oauth/callback`:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleTypeRole</key>
    <string>Editor</string>
    <key>CFBundleURLName</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>rqes</string>
    </array>
  </dict>
</array>
```

Alternatively, you can use [universal links](https://developer.apple.com/documentation/xcode/supporting-associated-domains).

### 4. Handling the callback

When the callback opens your app, take the `code` and `state` query parameters from the link and pass
them to `resume`, with the view controller that is on top. A signing has two such callbacks, one for
the service authorization and one for the credential authorization.

Any app or web page can open the callback link. While a signing is open, a callback that the SDK does
not wait for, or whose `state` is not the one of the open authorization, changes nothing.

If the user declines at the QTSP, the link carries an `error` and no `code`. Do not forward it: the
signing ends when the next one starts or when you call `reset()`.

Without a signing session, for example because iOS has closed your app while the user was in the
browser, `resume` throws `EudiRQESUiError`, so catch it and tell the user to start the signing again.

```swift
import EudiRQESUi
import SwiftUI

struct RootView: View {

  @State private var isRestartNeeded = false

  var body: some View {
    Text("Your app")
      .onOpenURL { url in
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        guard
          url.scheme == "rqes",
          let code = queryItems?.first(where: { $0.name == "code" })?.value,
          let state = queryItems?.first(where: { $0.name == "state" })?.value
        else {
          return
        }
        Task { await resumeSigning(code: code, state: state) }
      }
      .alert("Please start the signing again", isPresented: $isRestartNeeded) {}
  }

  private func resumeSigning(code: String, state: String) async {
    while UIApplication.shared.topViewController() == nil {
      try? await Task.sleep(for: .milliseconds(100))
    }
    guard let controller = UIApplication.shared.topViewController() else {
      return
    }
    do {
      try await EudiRQESUi.instance().resume(
        on: controller,
        authorizationCode: code,
        authorizationState: state
      )
    } catch {
      isRestartNeeded = true
    }
  }
}
```

`topViewController()` comes with the SDK. It returns `nil` until your app is active again, about half
a second after the callback, so the sample waits for it.

### 5. Initialization

Start the signing process with the URL of a local PDF. The file name must have an extension, for
example `.pdf`:

```swift
try await EudiRQESUi.instance().initiate(
  on: controller,
  fileUrl: fileUrl
)
```

The SDK reads the file until the session ends, also after the user returns from the browser. Keep the
file in its place until then. For a file outside your app, for example from
`UIDocumentPickerViewController`, either pass a copy or keep the access that
`startAccessingSecurityScopedResource()` gives you.

The SDK presents its screens over your view controller and drives the flow until either the success
screen completes or the user cancels. There is one signing at a time: if the screen of an earlier one
is still open, it shows the new document instead, and a dialog or a screen of your app that lies over
it is closed. If the earlier screen is open in another window, it is closed, and the new one opens over
your view controller.

### 6. Ending a session

The SDK ends the signing session when the user finishes or cancels. To end it from your app,
for example when the user logs out, call:

```swift
try await EudiRQESUi.instance().reset()
```

This closes the SDK's screen, forgets the authorization with the QTSP and deletes the signed
document. A session also stays open while the user is in the browser, or if your app closes the SDK's
screen in another way, so call `reset()` if the signing must not continue.

The SDK keeps the signed document in the temporary folder of your app until the session ends. If
the signing stops after the user has confirmed the certificate, a working copy of the document, made
by the underlying `RqesKit` library, stays in that folder until iOS or your app clears it. The
original file is never changed or deleted.

## Theming and rebranding

The SDK renders its own screens with **its own theme** — your app's global styling (tint color, fonts, etc.) is not applied to them, except for the tint color of the buttons in the navigation bar. It follows the system light/dark setting automatically (the colors and the wordmark that ship with the SDK provide matching light/dark variants). The theme is resolved once, from the `theme` you set on your `EudiRQESUiConfig`, when you create the `EudiRQESUi` instance — so it is effectively start-up configuration.

You can rebrand the SDK along three independent axes:

| What you change     | How                                                | Types / resources                                                                       |
|---------------------|----------------------------------------------------|-----------------------------------------------------------------------------------------|
| Colors & typography | Override `theme`                                   | `ThemeProtocol`, `ColorManagerProtocol`, `TypographyManagerProtocol`, `TypographyStyle` |
| Logos & images      | Replace the image assets shipped in the SDK bundle | `Images.xcassets` (`euWalletLogo`, `eudiTextLogo`, …)                                    |
| Text & labels       | Override `translations`                            | `LocalizableKey` (see [Configuration](#1-configuration))                                   |

> The public theming types live under `Sources/Infrastructure/Theme` (`ThemeProtocol`, `ColorManagerProtocol`, `TypographyManagerProtocol`, `TypographyStyle`). The SDK's built-in implementations (`AppTheme`, `ColorManager`, `TypographyManager`) are `internal`, so you supply your own conforming types rather than tweaking the defaults. Because the defaults are not visible outside the SDK, a custom `ThemeProtocol` must provide **both** `color` and `font` (there is no partial override) — mirror the defaults for the axis you don't intend to change.

### Colors and typography

Override the `theme` property of your config and return a custom `ThemeProtocol`. A theme is simply a colors provider plus a typography provider.

**Colors.** Implement `ColorManagerProtocol`; every role is a SwiftUI `Color` and all nine are required. The built-in defaults fall into three groups: the **brand** colors `success`, `successBackground` and `groupedBackground` ship as asset-catalog entries with light/dark variants; the **semantic** colors `primaryLabel`, `secondaryLabel`, `background` and `accent` resolve to the matching UIKit adaptive colors (`.label`, `.secondaryLabel`, `.systemBackground`, `.systemBlue`); and the **system** colors `black` and `white` resolve to plain black/white.

```swift
import SwiftUI
import EudiRQESUi

struct BrandColors: ColorManagerProtocol {
  var black: Color { .black }
  var white: Color { .white }

  var success: Color { Color(red: 0.17, green: 0.49, blue: 0.04) }
  var successBackground: Color { Color(red: 0.89, green: 0.93, blue: 0.91) }
  var groupedBackground: Color { Color(red: 0.92, green: 0.95, blue: 0.99) }

  var primaryLabel: Color { .primary }
  var secondaryLabel: Color { .secondary }
  var background: Color { Color(.systemBackground) }
  var accent: Color { Color("BrandAccent") } // e.g. from your app's asset catalog
}
```

**Typography.** Implement `TypographyManagerProtocol`; each of the 15 roles returns a `TypographyStyle(font:spacing:)`. Bundle your font files in your app target and reference them with `Font.custom(_:size:relativeTo:)` — passing `relativeTo:` keeps Dynamic Type scaling. Return `.system(...)` for any role you want to leave as the system font.

```swift
import SwiftUI
import EudiRQESUi

struct BrandTypography: TypographyManagerProtocol {

  private func custom(_ name: String, _ size: CGFloat, _ relativeTo: Font.TextStyle) -> TypographyStyle {
    TypographyStyle(font: .custom(name, size: size, relativeTo: relativeTo), spacing: 0)
  }

  var displayLarge: TypographyStyle  { custom("Brand-Bold", 34, .largeTitle) }
  var displayMedium: TypographyStyle { custom("Brand-Bold", 28, .title) }
  var displaySmall: TypographyStyle  { custom("Brand-Bold", 22, .title2) }

  var headlineLarge: TypographyStyle  { custom("Brand-Medium", 20, .title3) }
  var headlineMedium: TypographyStyle { custom("Brand-Medium", 17, .headline) }
  var headlineSmall: TypographyStyle  { custom("Brand-Medium", 15, .subheadline) }

  var titleLarge: TypographyStyle  { custom("Brand-Medium", 28, .title) }
  var titleMedium: TypographyStyle { custom("Brand-Medium", 22, .title2) }
  var titleSmall: TypographyStyle  { custom("Brand-Medium", 20, .title3) }

  var bodyLarge: TypographyStyle  { custom("Brand-Regular", 17, .body) }
  var bodyMedium: TypographyStyle { custom("Brand-Regular", 16, .callout) }
  var bodySmall: TypographyStyle  { custom("Brand-Regular", 13, .footnote) }

  var labelLarge: TypographyStyle  { custom("Brand-Medium", 17, .headline) }
  var labelMedium: TypographyStyle { custom("Brand-Regular", 12, .caption) }
  var labelSmall: TypographyStyle  { custom("Brand-Regular", 11, .caption2) }
}
```

Wire both providers into a theme and set it on your config:

```swift
struct BrandTheme: ThemeProtocol {
  var color: ColorManagerProtocol { BrandColors() }
  var font: TypographyManagerProtocol { BrandTypography() }
}

final class RQESConfigImpl: EudiRQESUiConfig {

  var rssps: [QTSPData] { ... }

  // Custom theme
  var theme: ThemeProtocol { BrandTheme() }
}
```

> **Building the SDK from source?** As an alternative to a custom `ColorManagerProtocol`, add a colorset named after the role (e.g. `accent`, `primaryLabel`, `success`) to `Sources/Resources/Colors.xcassets`; a matching-name entry takes precedence over the built-in default, so you can restyle individual roles without supplying a whole theme. Give it light and dark variants to keep adapting to the system appearance.

> **Building the SDK from source?** As an alternative to a custom `TypographyManagerProtocol`, drop your `.ttf`/`.otf` files into `Sources/Resources/` and add an `RQESFontConfig.plist` mapping the weight keys `bold`, `medium` and `regular` to the fonts' PostScript names. The bundled `TypographyManager` auto-registers the fonts at start-up and reads the plist; missing or empty entries fall back to system fonts.
> ```xml
> <dict>
>   <key>bold</key>    <string>YourFont-Bold</string>
>   <key>medium</key>  <string>YourFont-Medium</string>
>   <key>regular</key> <string>YourFont-Regular</string>
> </dict>
> ```

### Logos and images

The header and success screens show the EU Wallet mark and the EUDI wordmark, and several screens use status/step icons. These ship in the SDK's own asset catalog (`Sources/Resources/Images.xcassets`) and are referenced through generated symbols such as `Image(.euWalletLogo)` and `Image(.eudiTextLogo)`; they are **not** exposed through config. Unlike Android resource merging, iOS asset catalogs are bundled per-module, so you cannot shadow them from your app — rebrand them by **replacing the assets in the SDK bundle when you build the SDK from source / vendor it**, keeping the same asset names so the `Image(.…)` references keep resolving.

| Asset                               | Used for                          | Dark variant             |
|-------------------------------------|-----------------------------------|--------------------------|
| `euWalletLogo`                      | EU Wallet mark (header & success) | no                       |
| `eudiTextLogo`                      | EUDI wordmark (header & success)  | yes (`eudiTextLogoDark`) |
| `verified`                          | Relying-party "verified" badge    | no                       |
| `verifiedUser`                      | Document "verified user" icon     | no                       |
| `gpdGood`                           | Validation indicator              | no                       |
| `stepOne` / `stepTwo` / `stepThree` | Step indicators                   | no                       |

For an asset that has a dark variant (the wordmark), provide both the light and the `…Dark` image so the SDK keeps adapting to the system appearance.

### Text and labels

All user-facing copy is overridden through `translations` (see [Configuration](#1-configuration)): map any `LocalizableKey` to your own wording, keyed by language (`de`) or by language and region (`de_AT`). The SDK looks for the region first, then for the language; anything you don't override falls back to the built-in English defaults. The language is the one your app runs in, so your app must support it too. For keys that take a runtime value, keep the `%@` placeholder where the value should be inserted (for example `LocalizableKey.signedBy`).

```swift
var translations: [String: [LocalizableKey: String]] {
  [
    "en": [
      .selectDocument: "Choose a document",
      .signedBy: "Signed by %@"
    ],
    "de": [
      .selectDocument: "Dokument auswählen",
      .signedBy: "Signiert von %@"
    ]
  ]
}
```

## Error handling

The SDK reports errors that prevent it from starting or resuming as `EudiRQESUiError`:

- `EudiRQESUi.instance()` — thrown if the SDK has not been created.
- `EudiRQESUi.resume(...)` — thrown if there is no signing session (`initiate(...)` was not called,
  the session has ended, or iOS closed your app in the meantime).

Errors that occur during the flow (network, OAuth, signing) are shown on the SDK's screens, where the
user can try again or cancel. They are not thrown to your app; set `printLogs` to see the errors of
the signing service.

## How to contribute

We welcome contributions to this project. To ensure that the process is smooth for everyone
involved, follow the guidelines found in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Copyright (c) 2026 European Commission

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
