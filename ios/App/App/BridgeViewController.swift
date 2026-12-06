import UIKit
import Capacitor

class BridgeViewController: CAPBridgeViewController {
    private var lockX: NSKeyValueObservation?

    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(BetaTraceNativePlugin())
        bridge?.registerPluginInstance(BetaTraceAIPlugin())

        // The app scrolls inside <main>; the outer web view should never pan sideways (keyboard
        // show/hide or a stray transform can otherwise nudge it). Vertical stays as Capacitor set it.
        guard let scrollView = webView?.scrollView else { return }
        scrollView.alwaysBounceHorizontal = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.isDirectionalLockEnabled = true
        lockX = scrollView.observe(\.contentOffset) { sv, _ in
            if sv.contentOffset.x != 0 { sv.contentOffset.x = 0 }
        }
    }

    // The web app is dark graphite; keep status bar text light.
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}
