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
import UIKit

/// Presents a screen and counts how often it is told to close it.
final class RecordingViewController: UIViewController {

  private let isDismissalIgnored: Bool
  private(set) var dismissCount = 0
  private(set) var isPresenting = true
  private(set) var presentedScreens = [UIViewController]()

  override var presentedViewController: UIViewController? {
    isPresenting ? presentedScreens.last : nil
  }

  init(isDismissalIgnored: Bool = false) {
    self.isDismissalIgnored = isDismissalIgnored
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func present(
    _ viewControllerToPresent: UIViewController,
    animated flag: Bool,
    completion: (() -> Void)? = nil
  ) {
    presentedScreens.append(viewControllerToPresent)
    isPresenting = true
  }

  override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
    dismissCount += 1
    isPresenting = isDismissalIgnored
  }
}
