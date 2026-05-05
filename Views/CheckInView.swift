import SwiftUI

struct CheckInView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    @State private var energyLevel = 3.0
    @State private var hungerLevel = 3.0
    @State private var stressLevel = 2.0
    @State private var sorenessLevel = 1.0
    @State private var availableMinutes = 30.0
    @State private var notes = ""
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SectionPanel(title: "Check-In", subtitle: "Add how today feels so Velora can coach with better context.") {
                        VStack(spacing: 18) {
                            checkInSlider(title: "Energy", value: $energyLevel, range: 1...5, suffix: "/5")
                            checkInSlider(title: "Hunger", value: $hungerLevel, range: 1...5, suffix: "/5")
                            checkInSlider(title: "Stress", value: $stressLevel, range: 1...5, suffix: "/5")
                            checkInSlider(title: "Soreness", value: $sorenessLevel, range: 0...5, suffix: "/5")
                            checkInSlider(title: "Available time", value: $availableMinutes, range: 0...120, suffix: " min", step: 5)
                        }
                    }

                    SectionPanel(title: "Notes", subtitle: "Optional context for meals, workouts, schedule, or anything else.") {
                        TextEditor(text: $notes)
                            .frame(minHeight: 118)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                            )
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(BrandColors.gold)
                    }

                    Button {
                        Task {
                            await save()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Save Check-In")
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
            .navigationTitle("Check-In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }
            }
            .onAppear {
                applyLatestCheckIn()
            }
        }
    }

    private func checkInSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        suffix: String,
        step: Double = 1
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
                Spacer()
                Text("\(Int(value.wrappedValue))\(suffix)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.violet)
            }

            Slider(value: value, in: range, step: step)
                .tint(BrandColors.violet)
        }
    }

    private func applyLatestCheckIn() {
        guard let latest = appState.latestCheckIn else {
            return
        }

        energyLevel = Double(latest.energyLevel)
        hungerLevel = Double(latest.hungerLevel)
        stressLevel = Double(latest.stressLevel)
        sorenessLevel = Double(latest.sorenessLevel)
        availableMinutes = Double(latest.availableMinutes)
        notes = latest.notes
    }

    private func save() async {
        guard let user = appState.authenticatedUser else {
            errorMessage = "Sign in before saving a Check-In."
            return
        }

        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        let checkIn = CheckIn(
            id: UUID(),
            userId: user.id,
            checkedInAt: .now,
            energyLevel: Int(energyLevel),
            hungerLevel: Int(hungerLevel),
            stressLevel: Int(stressLevel),
            sorenessLevel: Int(sorenessLevel),
            availableMinutes: Int(availableMinutes),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        do {
            try await appState.saveCheckIn(checkIn)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
