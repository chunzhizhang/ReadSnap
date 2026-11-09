//
//  InteractivePopGestureEnabler.swift
//  ReadSnap — 自定义返回键 + 隐藏导航栏后，恢复系统左缘右滑返回
//

import SwiftUI
import UIKit

/// 挂在详情页上：重新打开 UINavigationController 的 interactivePopGesture。
struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {}

    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private weak var retainedNav: UINavigationController?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            enablePopGesture()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            // 离开详情后把 delegate 还回去，避免影响其它页面
            if retainedNav?.interactivePopGestureRecognizer?.delegate === self {
                retainedNav?.interactivePopGestureRecognizer?.delegate = nil
            }
            retainedNav = nil
        }

        private func enablePopGesture() {
            guard let nav = navigationController else { return }
            retainedNav = nav
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }

        /// 与详情页 ScrollView 并存：边缘右滑仍由系统 pop 手势优先
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            gestureRecognizer === navigationController?.interactivePopGestureRecognizer
        }
    }
}
