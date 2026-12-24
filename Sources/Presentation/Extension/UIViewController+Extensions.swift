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

extension UIViewController {

  /// Fills this screen with `child`.
  func embed(_ child: UIViewController) {
    addChild(child)
    child.view.translatesAutoresizingMaskIntoConstraints = false

    view.addSubview(child.view)

    NSLayoutConstraint.activate([
      child.view.topAnchor.constraint(equalTo: view.topAnchor),
      child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])
    child.didMove(toParent: self)
  }

  /// Whether this screen is open in the stack of screens that `other` belongs to, above or below it.
  func isOpen(with other: UIViewController) -> Bool {
    var screen = other
    while let presenter = screen.presentingViewController {
      screen = presenter
    }
    while let presented = screen.presentedViewController {
      if presented === self {
        return true
      }
      screen = presented
    }
    return false
  }

  /// Shows `child` instead of the content of this screen, and closes everything that is open over it,
  /// such as a dialog or a share sheet. One that is just closing is left alone, because UIKit would
  /// close this screen instead.
  func show(only child: UIViewController) {
    loadViewIfNeeded()
    if let presentedViewController, !presentedViewController.isBeingDismissed {
      dismiss(animated: false)
    }
    children.forEach {
      $0.willMove(toParent: nil)
      $0.view.removeFromSuperview()
      $0.removeFromParent()
    }
    embed(child)
  }
}
