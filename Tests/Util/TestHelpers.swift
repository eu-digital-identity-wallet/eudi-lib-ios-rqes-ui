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
import Cuckoo
import UIKit
@testable import EudiRQESUi

@MainActor
func waitUntil(
  timeout: TimeInterval = 1.5,
  _ condition: @escaping () -> Bool,
) async {
  let end = Date().addingTimeInterval(timeout)
  while !condition(), Date() < end {
    try? await Task.sleep(nanoseconds: 20_000_000)
  }
}

/// Starts a signing session whose screen is on display.
/// - Returns: The view controller that presents the screen.
@MainActor
func presentScreen(with router: MockRouterGraph) async throws -> RecordingViewController {
  let config = MockEudiRQESUiConfig()
  stub(config) { mock in
    when(mock.theme.get).thenReturn(AppTheme())
  }
  let presenter = RecordingViewController()
  stub(router) { mock in
    when(mock.clear()).thenDoNothing()
    when(mock.nextView(for: any())).thenReturn(StubPresentedViewController(presenter: presenter))
  }
  let eudiRQESUi = EudiRQESUi(config: config, router: router)
  try await eudiRQESUi.initiate(
    on: UIViewController(),
    fileUrl: TestConstants.mockDocumentData.uri
  )
  return presenter
}
