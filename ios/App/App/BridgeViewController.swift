import UIKit
import Capacitor

class BridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(BetaTraceNativePlugin())
    }

    // The web app is dark graphite; keep status bar text light.
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}
