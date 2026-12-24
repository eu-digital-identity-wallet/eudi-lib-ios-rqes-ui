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
import RqesKit
import Observation

@Copyable
struct CredentialSelectionState: ViewState {
  let isLoading: Bool
  let credentials: [CredentialDataUIModel]
  let error: ContentErrorView.Config?
  let credentialInfos: [CredentialInfo]
  let selectedCredential: CredentialInfo?
}

@Observable
final class CredentialSelectionViewModel<Router: RouterGraph>: ViewModel<Router, CredentialSelectionState> {

  @ObservationIgnored
  private let interactor: RQESInteractor
  @ObservationIgnored
  private let openUrl: @MainActor (URL) async -> Bool
  
  var document: DocumentData?
  var qtspName: String?
  
  init(
    router: Router,
    interactor: RQESInteractor,
    openUrl: @escaping @MainActor (URL) async -> Bool = UIApplication.shared.openURLIfPossible
  ) {
    self.interactor = interactor
    self.openUrl = openUrl
    super.init(
      router: router,
      initialState: CredentialSelectionState(
        isLoading: true,
        credentials: [],
        error: nil,
        credentialInfos: [],
        selectedCredential: nil
      )
    )
  }
  
  func initiate() async {
    do {
      try await fetchCredentials()
    } catch {
      setErrorState(.genericServiceErrorMessage) { [weak self] in
        self?.router.pop()
      }
    }
  }
  
  func setCertificate(_ certificate: CredentialDataUIModel? = nil) {
    Task {
      if let credential = viewState.credentialInfos.first(where: { $0.credentialID == certificate?.id}) {
        await interactor.saveCertificate(credential)
      }
    }
  }
  
  func nextStep() {
    openAuthorization()
  }
  
  private func retry() {
    setState {
      $0.copy(isLoading: true).copy(error: nil)
    }
    Task { await self.initiate() }
  }
  
  private func openAuthorization() {
    setState {
      $0.copy(isLoading: true).copy(error: nil)
    }
    Task {
      do {
        
        let authorizationUrl = try await interactor.openCredentialAuthrorizationURL()
        
        guard await openUrl(authorizationUrl) else {
          await interactor.cancelAuthorization()
          setBrowserErrorState()
          return
        }

        onPause()
      } catch {
        setServiceErrorState()
      }
    }
  }
  
  private func fetchCredentials() async throws {
    do {
      let credentials = try await interactor.fetchCredentials()
      switch credentials {
      case .success(let credentials) where credentials.isEmpty:
        setErrorState(.genericErrorCertificatesNotFound) { [weak self] in
          self?.router.pop()
        }
      case .success(let credentials):
        setState {
          $0.copy(
            isLoading: false,
            credentials: credentials.map { $0.toUi() },
            credentialInfos: credentials
          )
          .copy(error: nil)
        }
      case .failure:
        throw EudiRQESUiError.unableToFetchCredentials
      }
    } catch {
      throw EudiRQESUiError.unableToFetchCredentials
    }
  }
  
  private func setBrowserErrorState() {
    setErrorState(
      .unableToOpenBrowser,
      retryAction: { [weak self] in self?.openAuthorization() },
      cancelAction: { [weak self] in self?.setState { $0.copy(error: nil) } }
    )
  }

  private func setServiceErrorState() {
    setErrorState(.genericServiceErrorMessage) { [weak self] in
      self?.setState { $0.copy(error: nil) }
    }
  }

  private func setErrorState(
    _ desc: LocalizableKey,
    retryAction: (() -> ())? = nil,
    cancelAction: @escaping () -> ()
  ) {
    setState {
      $0.copy(
        isLoading: false,
        error: ContentErrorView.Config(
          title: .genericErrorMessage,
          description: desc,
          cancelAction: cancelAction,
          action: retryAction ?? { [weak self] in self?.retry() }
        )
      )
    }
  }
}
