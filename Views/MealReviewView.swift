import SwiftUI
import UIKit

struct MealCaptureFlowView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var sourceType: UIImagePickerController.SourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
    @State private var capturedImage: UIImage?
    @State private var capturedImageData: Data?

    var body: some View {
        Group {
            if let capturedImage, let capturedImageData {
                MealReviewView(
                    image: capturedImage,
                    imageData: capturedImageData,
                    onRetake: {
                        self.capturedImage = nil
                        self.capturedImageData = nil
                        sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
                    },
                    onFinished: {
                        dismiss()
                    }
                )
            } else {
                ZStack(alignment: .topTrailing) {
                    MealImagePicker(sourceType: sourceType) { image in
                        capturedImage = image
                        capturedImageData = image.jpegData(compressionQuality: 0.82)
                    } onCancel: {
                        dismiss()
                    }
                    .ignoresSafeArea()

                    if sourceType == .camera && UIImagePickerController.isSourceTypeAvailable(.photoLibrary) {
                        Button {
                            sourceType = .photoLibrary
                        } label: {
                            Label("Library", systemImage: "photo.on.rectangle")
                                .font(.callout.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .foregroundStyle(.white)
                        .padding(.top, 18)
                        .padding(.trailing, 16)
                    }
                }
            }
        }
    }
}

struct MealReviewView: View {
    @EnvironmentObject private var appState: AppState

    var image: UIImage
    var imageData: Data
    var onRetake: () -> Void
    var onFinished: () -> Void

    @State private var mealDetails = ""
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    mealPhoto
                    detailsEditor

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(BrandColors.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        Task {
                            await saveMeal()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Save Meal")
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isSaving)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(BrandBackground())
            .navigationTitle("Review Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        onFinished()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Retake") {
                        onRetake()
                    }
                    .foregroundStyle(BrandColors.violet)
                }
            }
        }
    }

    private var mealPhoto: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, minHeight: 250, maxHeight: 250)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.55), lineWidth: 1)
            )
            .panelStyle()
    }

    private var detailsEditor: some View {
        SectionPanel(title: "Meal details", subtitle: "Add anything you know about the meal before saving.") {
            TextEditor(text: $mealDetails)
                .frame(minHeight: 150)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                )
        }
    }

    private func saveMeal() async {
        errorMessage = nil

        let details = mealDetails.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !details.isEmpty else {
            errorMessage = "Add a few meal details before saving."
            return
        }

        isSaving = true
        defer { isSaving = false }

        let estimate = MealEstimateResult(
            mealName: details,
            servingsText: "",
            caloriesKcal: 0,
            proteinG: 0,
            carbsG: 0,
            fatG: 0,
            confidence: 0,
            assumptions: ["Awaiting AI nutrition estimate from saved photo and meal details."]
        )

        let meal = MealRecord(
            id: UUID(),
            capturedAt: .now,
            photoPath: nil,
            rawEstimate: estimate,
            finalUserEditedValues: estimate,
            healthKitWriteStatus: .notRequested
        )

        do {
            try await appState.saveMeal(meal)
            onFinished()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct MealImagePicker: UIViewControllerRepresentable {
    var sourceType: UIImagePickerController.SourceType
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = sourceType
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {
        guard picker.sourceType != sourceType else {
            return
        }

        picker.sourceType = sourceType
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onImage: (UIImage) -> Void
        private let onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
