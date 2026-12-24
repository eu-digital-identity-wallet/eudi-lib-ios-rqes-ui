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
import Observation

@Copyable
struct ServiceSelectionState: ViewState {
  let isLoading: Bool
  let services: [QTSPData]
  let error: ContentErrorView.Config?
}

@Observable
final class ServiceSelectionViewModel<Router: RouterGraph>: ViewModel<Router, ServiceSelectionState> {

  @ObservationIgnored
  private let interactor: RQESInteractor
  @ObservationIgnored
  private let openUrl: @MainActor (URL) async -> Bool

  var selectedItem: QTSPData?
  
  init(
    router: Router,
    interactor: RQESInteractor,
    openUrl: @escaping @MainActor (URL) async -> Bool = UIApplication.shared.openURLIfPossible
  ) {
    self.interactor = interactor
    self.openUrl = openUrl
    super.init(
      router: router,
      initialState: ServiceSelectionState(
        isLoading: false,
        services: [],
        error: nil
      )
    )
  }
  
  func initiate() async {
    
    let services = await interactor.getQTSps()
    
    if !services.isEmpty {
      setState {
        $0.copy(
          services: services
        )
        .copy(error: nil)
      }
    } else {
      setErrorState(.genericErrorQtspNotFound) { [weak self] in
        self?.router.pop()
      }
    }
  }
  
  func nextStep() {
    openAuthorization()
  }
  
  func openAuthorization() {
    let selectedItem = selectedItem
    setState {
      $0.copy(isLoading: true).copy(error: nil)
    }
    Task {
      do {
        guard let selectedItem else {
          throw EudiRQESUiError.noRQESServiceProvided
        }
        try await interactor.createRQESService(selectedItem)
        
        let authorizationUrl = try await interactor.openAuthrorizationURL()
        
        await interactor.updateQTSP(selectedItem)
        
        guard await openUrl(authorizationUrl) else {
          await interactor.cancelAuthorization()
          await interactor.updateQTSP(nil)
          setBrowserErrorState()
          return
        }

        onPause()
      } catch {
        setServiceErrorState()
      }
    }
  }
  
  private func retry() {
    Task { await self.initiate() }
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
      self?.router.pop()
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
