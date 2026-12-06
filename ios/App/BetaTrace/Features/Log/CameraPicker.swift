import SwiftUI
import UIKit

// STUB (hour-1). Owner C: UIImagePickerController(.camera) representable.
struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void
    init(onPick: @escaping (UIImage) -> Void) { self.onPick = onPick }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }
    func updateUIViewController(_ vc: UIViewController, context: Context) {}
}
