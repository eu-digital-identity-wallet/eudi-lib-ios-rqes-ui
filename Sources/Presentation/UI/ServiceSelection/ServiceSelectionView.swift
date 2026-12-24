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

struct ServiceSelectionView<Router: RouterGraph>: View {
  
  @Environment(\.localizationController) var localization
  @State var viewModel: ServiceSelectionViewModel<Router>

  init(with viewModel:ServiceSelectionViewModel<Router>) {
    self.viewModel = viewModel
  }

  var body: some View {
    ContentScreenView(
      canScroll: true,
      spacing: SPACING_LARGE_MEDIUM,
      title: .selectService,
      errorConfig: viewModel.viewState.error,
      isLoading: viewModel.viewState.isLoading
    ) {
      content(
        services: viewModel.viewState.services,
        selectedItem: $viewModel.selectedItem
      )
      .safeAreaInset(edge: .bottom) {
        proceedButton(
          isEnabled: viewModel.selectedItem != nil,
          isLoading: viewModel.viewState.isLoading
        )
      }
    }
    .task {
      await viewModel.initiate()
    }
  }

  private func proceedButton(isEnabled: Bool, isLoading: Bool) -> some View {
    WrapButtonView(
      style: .primary,
      title: localization.get(with: .proceed),
      isLoading: isLoading,
      isEnabled: isEnabled,
      onAction: viewModel.nextStep()
    )
    .padding(.bottom, SPACING_LARGE_MEDIUM)
  }
}

@MainActor
@ViewBuilder
private func content(
  services: [QTSPData],
  selectedItem: Binding<QTSPData?>
) -> some View {
  List(services, id: \.name) { item in
    HStack {
      Text(item.name)
        .font(EudiRQESUi.requireTheme().font.bodyMedium.font)
        .foregroundStyle(EudiRQESUi.requireTheme().color.primaryLabel)
      Spacer()
      if selectedItem.wrappedValue == item {
        Image(systemName: "checkmark")
          .foregroundColor(EudiRQESUi.requireTheme().color.accent)
          .accessibilityHidden(true)
      }
    }
    .listRowInsets(EdgeInsets())
    .contentShape(Rectangle())
    .onTapGesture {
      if selectedItem.wrappedValue == item {
        selectedItem.wrappedValue = nil
      } else {
        selectedItem.wrappedValue = item
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(selectedItem.wrappedValue == item ? [.isButton, .isSelected] : .isButton)
  }
  .listStyle(.plain)
}

#Preview {
  ContentScreenView(
    spacing: SPACING_LARGE_MEDIUM,
    title: .custom("Navigation Title")
  ) {
    content(
      services: [
        QTSPData(
          name: "Entrust",
          rsspId: "https://www.entrust.com",
          tsaUrl: nil,
          clientId: "clientId",
          clientSecret: "clientSecret",
          authFlowRedirectionURI: "authFlowRedirectionURI",
          hashAlgorithm: HashAlgorithmOID.SHA256,
          includeRevocationInfo: false
        )
      ],
      selectedItem: .constant(
        QTSPData(
          name: "Entrust",
          rsspId: "https://www.entrust.com",
          tsaUrl: nil,
          clientId: "clientId",
          clientSecret: "clientSecret",
          authFlowRedirectionURI: "authFlowRedirectionURI",
          hashAlgorithm: HashAlgorithmOID.SHA256,
          includeRevocationInfo: false
        )
      )
    )
  }
  .environment(\.localizationController, PreviewLocalizationController())
}

#Preview("Dark Mode") {
  ContentScreenView(
    spacing: SPACING_LARGE_MEDIUM,
    title: .custom("Navigation Title")
  ) {
    content(
      services: [
        QTSPData(
          name: "Entrust",
          rsspId: "https://www.entrust.com",
          tsaUrl: nil,
          clientId: "clientId",
          clientSecret: "clientSecret",
          authFlowRedirectionURI: "authFlowRedirectionURI",
          hashAlgorithm: HashAlgorithmOID.SHA256,
          includeRevocationInfo: false
        )
      ],
      selectedItem: .constant(
        QTSPData(
          name: "Entrust",
          rsspId: "https://www.entrust.com",
          tsaUrl: nil,
          clientId: "clientId",
          clientSecret: "clientSecret",
          authFlowRedirectionURI: "authFlowRedirectionURI",
          hashAlgorithm: HashAlgorithmOID.SHA256,
          includeRevocationInfo: false
        )
      )
    )
  }
  .darkModePreview()
  .environment(\.localizationController, PreviewLocalizationController())
}
