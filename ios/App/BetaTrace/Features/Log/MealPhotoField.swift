import PhotosUI
import SwiftUI

/// §4.3.7: 88 pt thumbnail with Remove, or a Take photo / Choose from library menu. Picks are saved with
/// `store.savePhoto` straight away; the meal sheet discards the ones it didn't keep (`discardPhotoIfUnused`).
/// `large: true` is the photo-first header: two big buttons instead of the menu.
struct MealPhotoField: View {
    @Binding var photoId: String?
    private let large: Bool
    init(photoId: Binding<String?>) { self.init(photoId: photoId, large: false) }
    init(photoId: Binding<String?>, large: Bool) { _photoId = photoId; self.large = large }

    @Environment(AppStore.self) private var store
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var item: PhotosPickerItem?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loading {
                HStack(spacing: 10) { ProgressView(); Text("Adding photo…").foregroundStyle(Color.textSecondary) }
                    .frame(minHeight: 44)
            } else if let id = photoId {
                thumbnail(id)
            } else if large {
                bigButtons
            } else {
                menu
            }
            if let error { FieldMessage(error) }
        }
        .photosPicker(isPresented: $showLibrary, selection: $item, matching: .images)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { add($0) }.ignoresSafeArea()
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            item = nil
            loading = true
            Task {
                defer { loading = false }
                if let data = try? await new.loadTransferable(type: Data.self), let img = UIImage(data: data) { add(img) }
                else { error = "Couldn't open that photo. Try another one." }
            }
        }
    }

    private func add(_ img: UIImage) {
        do { photoId = try store.savePhoto(img); error = nil } catch { self.error = "Couldn't save the photo. Try again." }
    }

    private func thumbnail(_ id: String) -> some View {
        HStack(spacing: 14) {
            Group {
                if let img = store.image(id) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    // Legacy remote photo path: kept on the meal, but there's no file on this iPhone.
                    Image(systemName: "photo").font(.title2).foregroundStyle(Color.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.surfaceOverlay)
                }
            }
            .frame(width: 88, height: 88)
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.borderSubtle))
            .accessibilityLabel(store.image(id) == nil ? "Photo not available on this iPhone" : "Meal photo")

            VStack(alignment: .leading, spacing: 4) {
                menu
                Button(role: .destructive) { photoId = nil } label: {
                    Label("Remove", systemImage: "trash").frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove photo")
            }
        }
    }

    private var menu: some View {
        Menu {
            if CameraPicker.isAvailable { Button("Take photo", systemImage: "camera") { showCamera = true } }
            Button("Choose from library", systemImage: "photo.on.rectangle") { showLibrary = true }
        } label: {
            Label(photoId == nil ? "Add photo" : "Replace", systemImage: photoId == nil ? "camera" : "arrow.triangle.2.circlepath")
                .frame(minHeight: 44)
        }
        .accessibilityLabel(photoId == nil ? "Add photo" : "Replace photo")
    }

    private var bigButtons: some View {
        HStack(spacing: 12) {
            if CameraPicker.isAvailable { big("Take photo", "camera.fill") { showCamera = true } }
            big("Choose photo", "photo.on.rectangle.angled") { showLibrary = true }
        }
    }

    private func big(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(Color.surfaceOverlay, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.borderDefault))
        }
        .buttonStyle(.plain)
    }
}
