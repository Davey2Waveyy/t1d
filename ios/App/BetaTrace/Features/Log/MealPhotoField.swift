import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct MealPhotoField: View {
    @Binding var photoId: String?
    init(photoId: Binding<String?>) { _photoId = photoId }
    var body: some View {
        ContentUnavailableView("Photo", systemImage: "camera", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
