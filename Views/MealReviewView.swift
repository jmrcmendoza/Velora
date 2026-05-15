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
    @State private var estimate: MealEstimateResult?
    @State private var reviewedMealName = ""
    @State private var reviewedServings = ""
    @State private var reviewedCalories = ""
    @State private var reviewedProtein = ""
    @State private var reviewedCarbs = ""
    @State private var reviewedFat = ""
    @State private var reviewedFiber = ""
    @State private var reviewedSugar = ""
    @State private var reviewedSaturatedFat = ""
    @State private var reviewedSodium = ""
    @State private var shouldWriteToAppleHealth = true
    @State private var errorMessage: String?
    @State private var statusMessage: String?
    @State private var isSaving = false
    @State private var isEstimating = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        mealPhoto
                        detailsEditor
                        if let estimate {
                            nutritionReview(estimate: estimate)
                                .id(MealReviewScrollTarget.nutritionReview)
                            healthWritebackToggle
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BrandColors.gold)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BrandColors.evergreen)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Button {
                            handlePrimaryAction()
                        } label: {
                            HStack {
                                Spacer()
                                if isSaving || isEstimating {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Text(estimate == nil ? "Estimate Meal" : "Save Meal")
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isSaving || isEstimating)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .onChange(of: estimate != nil) { _, hasEstimate in
                    guard hasEstimate else {
                        return
                    }

                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(MealReviewScrollTarget.nutritionReview, anchor: .top)
                    }
                }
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
            .onAppear {
                shouldWriteToAppleHealth = appState.isMealAppleHealthWritebackEnabled
            }
            .onChange(of: appState.isMealAppleHealthWritebackEnabled) { _, newValue in
                shouldWriteToAppleHealth = newValue
            }
            .onChange(of: shouldWriteToAppleHealth) { _, newValue in
                Task {
                    await appState.saveMealAppleHealthWritebackPreference(isEnabled: newValue)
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
        SectionPanel(title: "Meal details", subtitle: "Add anything you know so Velora can estimate more accurately.") {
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

    private func nutritionReview(estimate: MealEstimateResult) -> some View {
        SectionPanel(title: "Nutrition review", subtitle: "Adjust the estimate before saving. These reviewed numbers become your meal record.") {
            VStack(spacing: 12) {
                TextField("Meal name", text: $reviewedMealName)
                    .fieldStyle()
                TextField("Servings", text: $reviewedServings)
                    .fieldStyle()

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    nutritionField("Calories", text: $reviewedCalories, suffix: "kcal")
                    nutritionField("Protein", text: $reviewedProtein, suffix: "g")
                    nutritionField("Carbs", text: $reviewedCarbs, suffix: "g")
                    nutritionField("Fat", text: $reviewedFat, suffix: "g")
                    nutritionField("Fiber", text: $reviewedFiber, suffix: "g")
                    nutritionField("Sugar", text: $reviewedSugar, suffix: "g")
                    nutritionField("Sat. fat", text: $reviewedSaturatedFat, suffix: "g")
                    nutritionField("Sodium", text: $reviewedSodium, suffix: "mg")
                }

                if !estimate.assumptions.isEmpty {
                    Text(estimate.assumptions.joined(separator: " "))
                        .font(.footnote)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func nutritionField(_ title: String, text: Binding<String>, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal.opacity(0.66))
            HStack(spacing: 6) {
                TextField(title, text: text)
                    .keyboardType(.decimalPad)
                Text(suffix)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal.opacity(0.58))
            }
            .fieldStyle()
        }
    }

    private var healthWritebackToggle: some View {
        SectionPanel(title: "Apple Health", subtitle: healthWritebackSubtitle) {
            Toggle(isOn: $shouldWriteToAppleHealth) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Save nutrition to Apple Health")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(BrandColors.charcoal)
                    Text("Calories, macros, fiber, sugar, saturated fat, and sodium")
                        .font(.caption)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                }
            }
            .toggleStyle(SwitchToggleStyle(tint: BrandColors.violet))
        }
    }

    private var healthWritebackSubtitle: String {
        if appState.userSettings?.writebackConfirmationRequired == false {
            return "Reviewed calories, macros, fiber, sugar, saturated fat, and sodium will save automatically when Apple Health allows writes."
        }

        return "Automatic Apple Health saving is off in Settings, but you can turn it on for this meal."
    }

    private func handlePrimaryAction() {
        if estimate == nil {
            Task { await estimateMeal() }
            return
        }

        Task { await saveMeal() }
    }

    private func estimateMeal() async {
        errorMessage = nil
        statusMessage = nil

        let details = mealDetails.trimmingCharacters(in: .whitespacesAndNewlines)
        let estimationDetails = details.isEmpty ? "No extra meal details provided." : details

        isEstimating = true
        defer { isEstimating = false }

        do {
            let estimate = try await appState.estimateReviewedMeal(imageData: imageData, details: estimationDetails)
            self.estimate = estimate
            applyEstimateToForm(estimate)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveMeal(writeToAppleHealth: Bool? = nil) async {
        errorMessage = nil
        statusMessage = nil

        guard let estimate else {
            await estimateMeal()
            return
        }

        guard let reviewedValues else {
            errorMessage = "Check the nutrition numbers before saving."
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            let result = try await appState.saveReviewedMeal(
                imageData: imageData,
                estimate: estimate,
                reviewedValues: reviewedValues,
                writeToAppleHealth: writeToAppleHealth ?? shouldWriteToAppleHealth
            )
            if shouldWriteToAppleHealth && !result.didSaveToAppleHealth {
                errorMessage = result.appleHealthMessage ?? "Meal saved, but Apple Health did not accept the nutrition write."
                return
            }
            onFinished()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var reviewedValues: MealEstimateResult? {
        guard
            let calories = Double(reviewedCalories),
            let protein = Double(reviewedProtein),
            let carbs = Double(reviewedCarbs),
            let fat = Double(reviewedFat),
            let fiber = Double(reviewedFiber),
            let sugar = Double(reviewedSugar),
            let saturatedFat = Double(reviewedSaturatedFat),
            let sodium = Double(reviewedSodium)
        else {
            return nil
        }

        guard calories >= 0, protein >= 0, carbs >= 0, fat >= 0, fiber >= 0, sugar >= 0, saturatedFat >= 0, sodium >= 0 else {
            return nil
        }

        let mealName = reviewedMealName.trimmingCharacters(in: .whitespacesAndNewlines)

        return MealEstimateResult(
            mealName: mealName.isEmpty ? "Meal" : mealName,
            servingsText: reviewedServings.trimmingCharacters(in: .whitespacesAndNewlines),
            caloriesKcal: calories,
            proteinG: protein,
            carbsG: carbs,
            fatG: fat,
            fiberG: fiber,
            sugarG: sugar,
            saturatedFatG: saturatedFat,
            sodiumMg: sodium,
            confidence: estimate?.confidence ?? 0,
            assumptions: estimate?.assumptions ?? []
        )
    }

    private func applyEstimateToForm(_ estimate: MealEstimateResult) {
        reviewedMealName = estimate.mealName
        reviewedServings = estimate.servingsText
        reviewedCalories = formattedNumber(estimate.caloriesKcal)
        reviewedProtein = formattedNumber(estimate.proteinG)
        reviewedCarbs = formattedNumber(estimate.carbsG)
        reviewedFat = formattedNumber(estimate.fatG)
        reviewedFiber = formattedNumber(estimate.fiberG)
        reviewedSugar = formattedNumber(estimate.sugarG)
        reviewedSaturatedFat = formattedNumber(estimate.saturatedFatG)
        reviewedSodium = formattedNumber(estimate.sodiumMg)
    }

    private func formattedNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

private enum MealReviewScrollTarget {
    static let nutritionReview = "nutritionReview"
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
