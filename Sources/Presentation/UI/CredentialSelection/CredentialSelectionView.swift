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

struct CredentialSelectionView<Router: RouterGraph>: View {
  
  @Environment(\.localizationController) var localization
  @State private var viewModel: CredentialSelectionViewModel<Router>

  @State private var selectedItem: CredentialDataUIModel?

  init(with viewModel:CredentialSelectionViewModel<Router>) {
    self.viewModel = viewModel
  }

  var body: some View {
    ContentScreenView(
      canScroll: true,
      spacing: SPACING_LARGE_MEDIUM,
      title: .selectCertificate,
      errorConfig: viewModel.viewState.error,
      isLoading: viewModel.viewState.isLoading
    ) {
      content(
        localization: localization,
        credentials: viewModel.viewState.credentials,
        selectedItem: $selectedItem
      )
      .onChange(of: selectedItem) { _, newValue in
        if let newValue {
          viewModel.setCertificate(newValue)
        } else {
          viewModel.setCertificate(nil)
        }
      }
      .safeAreaInset(edge: .bottom) {
        proceedButton(
          isEnabled: selectedItem != nil,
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
  localization: LocalizationController,
  credentials: [CredentialDataUIModel],
  selectedItem: Binding<CredentialDataUIModel?>
) -> some View {
  List(credentials) { item in
    HStack {
      Text(localization.get(with: item.name))
        .font(EudiRQESUi.requireTheme().font.bodyMedium.font)
        .foregroundStyle(EudiRQESUi.requireTheme().color.primaryLabel)
      Spacer()
      if item.id == selectedItem.wrappedValue?.id {
        Image(systemName: "checkmark")
          .foregroundColor(EudiRQESUi.requireTheme().color.accent)
          .accessibilityHidden(true)
      }
    }
    .listRowInsets(EdgeInsets())
    .contentShape(Rectangle())
    .onTapGesture {
      if item.id == selectedItem.wrappedValue?.id {
        selectedItem.wrappedValue = nil
      } else {
        selectedItem.wrappedValue = item
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(item.id == selectedItem.wrappedValue?.id ? [.isButton, .isSelected] : .isButton)
  }
  .listStyle(.plain)
}

#Preview {
    ContentScreenView(
      spacing: SPACING_LARGE_MEDIUM,
      title: .custom("Select certificate")
    ) {
      content(
        localization: PreviewLocalizationController(),
        credentials: [
          CredentialDataUIModel(id: "1", name: .custom("Certificate 1")),
          CredentialDataUIModel(id: "2", name: .custom("Certificate 2")),
          CredentialDataUIModel(id: "4", name: .custom("Certificate 3"))
        ],
        selectedItem: .constant(CredentialDataUIModel(id: "4", name: .custom("Certificate 3")))
      )
    }
    .environment(\.localizationController, PreviewLocalizationController())
    .lightModePreview()
}

#Preview("Dark Mode") {
    ContentScreenView(
      spacing: SPACING_LARGE_MEDIUM,
      title: .custom("Select certificate")
    ) {
      content(
        localization: PreviewLocalizationController(),
        credentials: [
          CredentialDataUIModel(id: "1", name: .custom("Certificate 1")),
          CredentialDataUIModel(id: "2", name: .custom("Certificate 2")),
          CredentialDataUIModel(id: "4", name: .custom("Certificate 3"))
        ],
        selectedItem: .constant(CredentialDataUIModel(id: "4", name: .custom("Certificate 3")))
      )
    }
    .environment(\.localizationController, PreviewLocalizationController())
    .darkModePreview()
}
