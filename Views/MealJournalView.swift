import SwiftUI

struct MealJournalView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedDate = Date()
    @State private var isLoading = false
    @State private var isCapturing = false
    @State private var editor: MealEditorContext?
    @State private var pendingDelete: MealRecord?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    DatePicker("Meals for", selection: $selectedDate, in: ...Date(), displayedComponents: .date)
                        .font(.headline).padding(.vertical, 8)
                    let meals = appState.journalMeals(on: selectedDate)
                    if isLoading && meals.isEmpty {
                        ProgressView("Opening meals").frame(maxWidth: .infinity).padding()
                    } else if meals.isEmpty {
                        ContentUnavailableView("No meals recorded", systemImage: "fork.knife", description: Text("Add a meal for this day or choose another date."))
                    } else {
                        SectionPanel(title: "Recorded meals", subtitle: "\(meals.count) meals · \(Int(meals.dietaryTotals.caloriesKcal)) kcal") {
                            ForEach(meals) { meal in
                                VStack(alignment: .leading, spacing: 10) {
                                    Button {
                                        editor = MealEditorContext(meal: meal, mode: .edit)
                                    } label: {
                                        HStack(alignment: .top) {
                                            VStack(alignment: .leading, spacing: 5) {
                                                Text(meal.finalUserEditedValues.mealName).font(.headline)
                                                Text("\(meal.capturedAt.formatted(date: .omitted, time: .shortened)) · \(Int(meal.finalUserEditedValues.caloriesKcal)) kcal · \(NutritionNumber.format(meal.finalUserEditedValues.proteinG)) g protein")
                                                    .font(.subheadline).foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right").accessibilityHidden(true)
                                        }
                                        .foregroundStyle(BrandColors.charcoal).contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    Text(appState.mealStatus(for: meal.id)).font(.caption).foregroundStyle(.secondary)
                                    HStack {
                                        Button("Repeat meal", systemImage: "arrow.clockwise") { editor = MealEditorContext(meal: meal, mode: .repeatMeal) }
                                        Spacer()
                                        Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = meal }
                                    }.font(.callout)
                                }.padding(.vertical, 8)
                                if meal.id != meals.last?.id { Divider() }
                            }
                        }
                    }
                    Text(appState.mealSyncStatus).font(.footnote).foregroundStyle(.secondary)
                    if appState.pendingMealOperationCount > 0 {
                        SectionPanel(title: "Pending updates", subtitle: appState.pendingDeletionCount > 0 ? "\(appState.pendingDeletionCount) deleted meals still have cleanup to finish." : "Your meals are safe on this device.") {
                            Text("Health updates are retried only when you choose. Cloud updates also retry when you refresh.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Retry pending updates", systemImage: "arrow.triangle.2.circlepath") {
                                Task { await appState.retryPendingMeals(); _ = await appState.loadMealJournal(on: selectedDate) }
                            }
                        }
                    }
                    if let errorMessage { Text(errorMessage).font(.callout).foregroundStyle(BrandColors.error) }
                }.padding(20)
            }
            .background(BrandBackground())
            .navigationTitle("Meals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Scan a meal", systemImage: "camera") { isCapturing = true }
                        Button("Add manually", systemImage: "square.and.pencil") { editor = .manual(on: selectedDate) }
                    } label: { Label("Add meal", systemImage: "plus") }
                }
            }
            .task(id: Calendar.current.startOfDay(for: selectedDate)) {
                isLoading = true
                _ = await appState.loadMealJournal(on: selectedDate)
                isLoading = false
            }
            .refreshable { _ = await appState.loadMealJournal(on: selectedDate) }
            .sheet(isPresented: $isCapturing) { MealCaptureFlowView().environmentObject(appState) }
            .sheet(item: $editor) { context in MealJournalEditor(context: context).environmentObject(appState) }
            .confirmationDialog("Delete this meal?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                if let meal = pendingDelete {
                    Button("Delete meal", role: .destructive) {
                        Task {
                            do { try await appState.deleteMeal(meal) }
                            catch { errorMessage = error.localizedDescription }
                            pendingDelete = nil
                        }
                    }
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: { Text("The meal will be removed from Velora. Any nutrition saved by Velora in Apple Health will also be removed when access is available.") }
        }
    }
}

private struct MealEditorContext: Identifiable {
    enum Mode { case edit, repeatMeal, manual }
    let id = UUID()
    var meal: MealRecord
    var mode: Mode

    static func manual(on date: Date) -> Self {
        let values = MealEstimateResult(mealName: "", servingsText: "1 serving", caloriesKcal: 0, proteinG: 0, carbsG: 0, fatG: 0, confidence: 1, assumptions: ["Entered manually"])
        return Self(meal: MealRecord(id: UUID(), capturedAt: min(date, .now), rawEstimate: values, finalUserEditedValues: values, healthKitWriteStatus: .notRequested, healthKitSampleIds: []), mode: .manual)
    }
}

private struct MealJournalEditor: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    let context: MealEditorContext
    @State private var mealID: UUID
    @State private var mealName: String
    @State private var servings: String
    @State private var capturedAt: Date
    @State private var numbers: [String]
    @State private var portion = 1.0
    @State private var writeToHealth = true
    @State private var showValidation = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmDiscard = false
    private let labels = ["Calories (kcal)", "Protein (g)", "Carbs (g)", "Fat (g)", "Fiber (g)", "Sugar (g)", "Saturated fat (g)", "Sodium (mg)"]

    init(context: MealEditorContext) {
        self.context = context
        let values = context.meal.finalUserEditedValues
        _writeToHealth = State(initialValue: context.mode == .edit
            ? context.meal.healthKitWriteStatus == .saved || !context.meal.healthKitSampleIds.isEmpty
            : true)
        _mealID = State(initialValue: context.mode == .edit ? context.meal.id : UUID())
        _mealName = State(initialValue: values.mealName)
        _servings = State(initialValue: values.servingsText)
        _capturedAt = State(initialValue: context.mode == .repeatMeal ? .now : min(context.meal.capturedAt, .now))
        _numbers = State(initialValue: [values.caloriesKcal, values.proteinG, values.carbsG, values.fatG, values.fiberG, values.sugarG, values.saturatedFatG, values.sodiumMg].map { NutritionNumber.format($0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal") {
                    TextField("Meal name", text: $mealName)
                    TextField("Servings", text: $servings)
                    DatePicker("Meal time", selection: $capturedAt, in: ...Date())
                    Stepper("Portion: \(NutritionNumber.format(portion))×", value: $portion, in: 0.25...8, step: 0.25)
                        .onChange(of: portion) { old, new in
                            numbers = numbers.map { text in NutritionNumber.parse(text).map { NutritionNumber.format($0 * new / old) } ?? text }
                        }
                }
                Section("Calories and macros") { ForEach(0..<4, id: \.self) { numericField($0) } }
                Section { DisclosureGroup("More nutrition details") { ForEach(4..<8, id: \.self) { numericField($0) } } }
                Section {
                    Toggle("Save nutrition to Apple Health", isOn: $writeToHealth)
                        .disabled(context.mode == .edit && context.meal.healthKitWriteStatus == .saved)
                    Text(context.mode == .edit && context.meal.healthKitWriteStatus == .saved
                         ? "Edits also update nutrition previously saved to Apple Health."
                         : "Your reviewed meal is saved in Velora even when Health or cloud sync is unavailable.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let errorMessage { Section { Text(errorMessage).foregroundStyle(BrandColors.error) } }
            }
            .navigationTitle(context.mode == .edit ? "Edit meal" : "Review meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { confirmDiscard = true }.disabled(isSaving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: {
                        if isSaving { ProgressView() } else { Text("Save") }
                    }.disabled(isSaving)
                }
            }
            .confirmationDialog("Discard this meal review?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled()
        .onAppear {
            if context.mode == .edit { writeToHealth = appState.wantsHealthWrite(for: context.meal.id) }
        }
    }

    private func numericField(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(labels[index], text: $numbers[index]).keyboardType(.decimalPad)
                .accessibilityLabel(labels[index])
            if showValidation && NutritionNumber.parse(numbers[index]) == nil {
                Text("Enter a valid, nonnegative number.").font(.caption).foregroundStyle(BrandColors.error)
            }
        }
    }

    private func save() async {
        showValidation = true
        let values = numbers.compactMap { NutritionNumber.parse($0) }
        guard values.count == 8, !mealName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Add a meal name and check the nutrition fields."
            return
        }
        var reviewed = context.meal.finalUserEditedValues
        reviewed.mealName = mealName.trimmingCharacters(in: .whitespacesAndNewlines)
        reviewed.servingsText = servings
        reviewed.caloriesKcal = values[0]; reviewed.proteinG = values[1]; reviewed.carbsG = values[2]; reviewed.fatG = values[3]
        reviewed.fiberG = values[4]; reviewed.sugarG = values[5]; reviewed.saturatedFatG = values[6]; reviewed.sodiumMg = values[7]
        isSaving = true
        defer { isSaving = false }
        do {
            if context.mode == .edit {
                var meal = context.meal
                meal.capturedAt = capturedAt
                meal.finalUserEditedValues = reviewed
                try await appState.updateMeal(meal, writeToHealth: writeToHealth)
            } else {
                let image = context.meal.displayPhotoPath.flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
                _ = try await appState.saveReviewedMeal(imageData: image, estimate: context.meal.rawEstimate,
                    reviewedValues: reviewed, mealDetails: servings, mealID: mealID,
                    capturedAt: capturedAt, writeToHealth: writeToHealth)
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
