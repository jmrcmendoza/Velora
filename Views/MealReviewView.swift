import SwiftUI
import UIKit

struct MealCaptureFlowView: View {
    @Environment(\.dismiss) private var dismiss

    var onMealSaved: (MealEstimateResult) -> Void = { _ in }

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
                    onMealSaved: onMealSaved,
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
    var onMealSaved: (MealEstimateResult) -> Void = { _ in }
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
    @State private var isNutritionReviewHighlighted = false
    @State private var shouldScrollToMealError = false
    @State private var isShowingMealTemplateBrowser = false
    @State private var pendingDiscardAction: MealDiscardAction?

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
                                .resultRevealHighlight(isNutritionReviewHighlighted)
                            healthWritebackToggle
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BrandColors.gold)
                                .fixedSize(horizontal: false, vertical: true)
                                .id(MealReviewScrollTarget.errorMessage)
                        }

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BrandColors.evergreen)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 112)
                }
                .onChange(of: estimate != nil) { _, hasEstimate in
                    guard hasEstimate else {
                        return
                    }

                    triggerNutritionReviewHighlight()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(MealReviewScrollTarget.nutritionReview, anchor: .top)
                    }
                }
                .onChange(of: shouldScrollToMealError) { _, shouldScroll in
                    guard shouldScroll else {
                        return
                    }

                    shouldScrollToMealError = false
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(MealReviewScrollTarget.errorMessage, anchor: .center)
                    }
                }
            }
            .background(BrandBackground())
            .navigationTitle("Review Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        requestDismiss(.finish)
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Retake") {
                        requestDismiss(.retake)
                    }
                    .foregroundStyle(BrandColors.violet)
                }
            }
            .safeAreaInset(edge: .bottom) {
                StickyActionBar {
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
            }
            .confirmationDialog(
                "Discard this meal review?",
                isPresented: isDiscardConfirmationPresented,
                titleVisibility: .visible,
                presenting: pendingDiscardAction
            ) { action in
                Button("Discard Changes", role: .destructive) {
                    performDiscard(action)
                }
                Button("Keep Editing", role: .cancel) {
                    pendingDiscardAction = nil
                }
            } message: { _ in
                Text("Your generated estimate and reviewed values will be lost.")
            }
            .sheet(isPresented: $isShowingMealTemplateBrowser) {
                MealDetailTemplateBrowserSheet(
                    templates: browsableMealDetailTemplates,
                    isFiltering: !MealDetailTemplate.normalizedTitle(for: mealDetails).isEmpty
                ) { template in
                    applyMealDetailTemplate(template)
                    isShowingMealTemplateBrowser = false
                }
            }
            .onAppear {
                shouldWriteToAppleHealth = appState.isMealAppleHealthWritebackEnabled
                Task {
                    await appState.refreshNutritionWriteAuthorizationStatus()
                    await appState.refreshMealDetailTemplates()
                }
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

    private var hasUnsavedReview: Bool {
        estimate != nil
    }

    private var isDiscardConfirmationPresented: Binding<Bool> {
        Binding(
            get: { pendingDiscardAction != nil },
            set: { isPresented in
                if !isPresented {
                    pendingDiscardAction = nil
                }
            }
        )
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
            VStack(alignment: .leading, spacing: 12) {
                if estimate == nil && !visibleMealDetailTemplates.isEmpty {
                    mealDetailSuggestions
                }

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
    }

    private var mealDetailSuggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Suggestions")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal.opacity(0.62))

                Spacer()

                Button {
                    isShowingMealTemplateBrowser = true
                } label: {
                    Label("All", systemImage: "list.bullet")
                        .font(.caption.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                .foregroundStyle(BrandColors.violet)
                .accessibilityLabel("Browse all meal suggestions")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visibleMealDetailTemplates) { template in
                        mealDetailSuggestionButton(template)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var visibleMealDetailTemplates: [MealDetailTemplate] {
        guard let mostRecent = appState.mealDetailTemplates.max(by: mealDetailTemplateRecentComparator) else {
            return []
        }

        let mostUsed = appState.mealDetailTemplates
            .filter { $0.id != mostRecent.id }
            .sorted(by: mealDetailTemplateUseComparator)
            .prefix(3)

        return [mostRecent] + mostUsed
    }

    private var browsableMealDetailTemplates: [MealDetailTemplate] {
        let query = MealDetailTemplate.normalizedTitle(for: mealDetails)
        let templates = appState.mealDetailTemplates.filter { template in
            guard !query.isEmpty else {
                return true
            }

            return template.normalizedTitle.contains(query)
                || template.details.lowercased().contains(query)
        }

        return templates
            .sorted {
                if $0.lastUsedAt != $1.lastUsedAt {
                    return $0.lastUsedAt > $1.lastUsedAt
                }
                return $0.useCount > $1.useCount
            }
            .map { $0 }
    }

    private func mealDetailSuggestionButton(_ template: MealDetailTemplate) -> some View {
        Button {
            applyMealDetailTemplate(template)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "text.badge.plus")
                    .font(.caption2.weight(.bold))
                Text(template.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .foregroundStyle(BrandColors.evergreen)
            .frame(maxWidth: 180, alignment: .leading)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(BrandColors.sage.opacity(0.34))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Use \(template.title) meal details")
    }

    private func applyMealDetailTemplate(_ template: MealDetailTemplate) {
        mealDetails = template.details
        AppHaptics.success()
    }

    private func mealDetailTemplateRecentComparator(_ lhs: MealDetailTemplate, _ rhs: MealDetailTemplate) -> Bool {
        if lhs.lastUsedAt != rhs.lastUsedAt {
            return lhs.lastUsedAt < rhs.lastUsedAt
        }
        return lhs.useCount < rhs.useCount
    }

    private func mealDetailTemplateUseComparator(_ lhs: MealDetailTemplate, _ rhs: MealDetailTemplate) -> Bool {
        if lhs.useCount != rhs.useCount {
            return lhs.useCount > rhs.useCount
        }
        return lhs.lastUsedAt > rhs.lastUsedAt
    }

    private func nutritionReview(estimate: MealEstimateResult) -> some View {
        SectionPanel(title: "Nutrition review", subtitle: "Adjust the estimate before saving. These reviewed numbers become your meal record.") {
            VStack(spacing: 12) {
                MealEstimateConfidenceView(estimate: estimate)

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
        switch appState.healthNutritionWriteStatus {
        case .authorized:
            return "Reviewed nutrition will save to Apple Health. Saved entries may appear under Data from Velora in Health."
        case .partial(_, let missing):
            return "Velora can save allowed nutrition fields. Missing access: \(missing.mealReviewSummaryText)."
        case .deniedOrMissing:
            if appState.userSettings?.writebackConfirmationRequired == false {
                return "Velora will request nutrition write access from the Health access sheet when you save."
            }
            return "Automatic Apple Health saving is off in Settings, but you can turn it on for this meal."
        case .unavailable(let message):
            return message
        }
    }

    private func handlePrimaryAction() {
        if estimate == nil {
            Task { await estimateMeal() }
            return
        }

        Task { await saveMeal() }
    }

    private func requestDismiss(_ action: MealDiscardAction) {
        guard hasUnsavedReview else {
            performDiscard(action)
            return
        }

        pendingDiscardAction = action
    }

    private func performDiscard(_ action: MealDiscardAction) {
        pendingDiscardAction = nil
        switch action {
        case .finish:
            onFinished()
        case .retake:
            onRetake()
        }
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
            AppHaptics.success()
        } catch {
            errorMessage = error.localizedDescription
            AppHaptics.error()
            shouldScrollToMealError = true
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
            AppHaptics.error()
            shouldScrollToMealError = true
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            let result = try await appState.saveReviewedMeal(
                imageData: imageData,
                estimate: estimate,
                reviewedValues: reviewedValues,
                mealDetails: mealDetails,
                writeToAppleHealth: writeToAppleHealth ?? shouldWriteToAppleHealth
            )
            if shouldWriteToAppleHealth && !result.didSaveToAppleHealth {
                errorMessage = result.appleHealthMessage ?? "Meal saved, but Apple Health did not accept the nutrition write."
                AppHaptics.error()
                shouldScrollToMealError = true
                return
            }
            AppHaptics.success()
            onMealSaved(reviewedValues)
            onFinished()
        } catch {
            errorMessage = error.localizedDescription
            AppHaptics.error()
            shouldScrollToMealError = true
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

    private func triggerNutritionReviewHighlight() {
        isNutritionReviewHighlighted = true
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            isNutritionReviewHighlighted = false
        }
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
    static let errorMessage = "mealErrorMessage"
}

private enum MealDiscardAction: Identifiable {
    case finish
    case retake

    var id: String {
        switch self {
        case .finish:
            "finish"
        case .retake:
            "retake"
        }
    }
}

private struct MealEstimateConfidenceView: View {
    var estimate: MealEstimateResult

    private var confidence: MealEstimateConfidence {
        MealEstimateConfidence(value: estimate.confidence)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                BrandInfoChip(
                    title: confidence.title,
                    systemImage: confidence.systemImage,
                    tint: confidence.tint
                )

                Text(confidence.detail)
                    .font(.footnote)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !estimate.assumptions.isEmpty {
                FlowLayout(spacing: 8, rowSpacing: 8) {
                    ForEach(estimate.assumptions, id: \.self) { assumption in
                        BrandInfoChip(
                            title: assumption,
                            systemImage: "info.circle",
                            tint: BrandColors.charcoal.opacity(0.72)
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(confidence.tint.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(confidence.tint.opacity(0.28), lineWidth: 1)
        )
    }
}

private struct MealDetailTemplateBrowserSheet: View {
    @Environment(\.dismiss) private var dismiss

    var templates: [MealDetailTemplate]
    var isFiltering: Bool
    var onSelect: (MealDetailTemplate) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if templates.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "fork.knife.circle")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(BrandColors.violet)

                        Text(isFiltering ? "No matching meals" : "No saved suggestions yet")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(BrandColors.charcoal)

                        Text(isFiltering ? "Try a shorter detail or clear the text box." : "Saved meal details will appear here after you review a meal.")
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BrandBackground())
                } else {
                    List {
                        ForEach(templates) { template in
                            Button {
                                onSelect(template)
                            } label: {
                                MealDetailTemplateRow(template: template)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Use \(template.title) meal details")
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(BrandBackground())
                }
            }
            .navigationTitle("Meal Suggestions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }
            }
        }
    }
}

private struct MealDetailTemplateRow: View {
    var template: MealDetailTemplate

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "text.badge.plus")
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.violet)
                .frame(width: 28, height: 28)
                .background(BrandColors.sage.opacity(0.32))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 5) {
                Text(template.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
                    .lineLimit(1)

                Text(template.previewText)
                    .font(.footnote)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .lineLimit(2)

                Text(metadataText)
                    .font(.caption)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.5))
            }

            Spacer(minLength: 8)
        }
        .padding(.vertical, 7)
    }

    private var metadataText: String {
        let useText = template.useCount == 1 ? "Used once" : "Used \(template.useCount) times"
        let dateText = template.lastUsedAt.formatted(date: .abbreviated, time: .omitted)
        return "\(useText) - \(dateText)"
    }
}

private extension Array where Element == String {
    var mealReviewSummaryText: String {
        let visibleItems = prefix(3).joined(separator: ", ")
        if count > 3 {
            return "\(visibleItems), and \(count - 3) more"
        }
        return visibleItems
    }
}

private struct MealEstimateConfidence {
    var value: Double

    var title: String {
        switch normalized {
        case 0.75...:
            "High confidence"
        case 0.55..<0.75:
            "Medium confidence"
        default:
            "Needs review"
        }
    }

    var detail: String {
        if normalized <= 0 {
            return "AI confidence was not available, so review the numbers closely."
        }

        return "\(Int((normalized * 100).rounded()))% estimate confidence"
    }

    var systemImage: String {
        switch normalized {
        case 0.75...:
            "checkmark.seal.fill"
        case 0.55..<0.75:
            "scope"
        default:
            "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch normalized {
        case 0.75...:
            BrandColors.evergreen
        case 0.55..<0.75:
            BrandColors.violet
        default:
            BrandColors.gold
        }
    }

    private var normalized: Double {
        min(max(value, 0), 1)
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
