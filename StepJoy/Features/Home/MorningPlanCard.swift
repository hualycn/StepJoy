import SwiftUI

struct MorningPlanCard: View {
    let state: AppState
    let choose: (MorningPlan?) -> Void
    @Binding var expanded: Bool?
    @Environment(\.currentArtForecast) private var forecast
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let morning =
            forecast.light == .morning
            || (forecast.light == .daytime && Calendar.current.component(.hour, from: .now) < 12)
        let selected = state.planDay == forecast.day ? state.planGoal : nil
        let open = expanded ?? (morning && selected == nil)
        VStack(alignment: .leading, spacing: 12) {
            Button {
                expanded = !open
            } label: {
                let title = Label("晨间旅行计划", systemImage: "sunrise.fill")
                    .font(.themeSectionTitle)
                    .foregroundStyle(.primary)
                let chevron = Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        title.fixedSize()
                        Spacer(minLength: 8)
                        summary(selected: selected, open: open).fixedSize()
                        chevron
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            title
                            summary(selected: selected, open: open)
                        }
                        Spacer(minLength: 8)
                        chevron
                    }
                }
            }
            .accessibilityIdentifier("morning.plan")

            if open {
                if typeSize.isAccessibilitySize {
                    stackedChoices(selected: selected)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack { choices(selected: selected, singleLine: true) }
                        stackedChoices(selected: selected)
                    }
                }
                Text("只调整今天，明天恢复 \(Formatters.steps(state.dailyStepGoal)) 步。")
                    .font(.themeFootnote)
                    .foregroundStyle(.secondary)
                if selected != nil {
                    Button("沿用常规目标") {
                        choose(nil)
                        expanded = false
                    }
                    .font(.themeFootnote)
                }
            }
        }
        .onChange(of: forecast.day) { _, _ in expanded = nil }
        .padding(16)
        .background(Color.themeCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    @ViewBuilder private func summary(selected: Int?, open: Bool) -> some View {
        if let selected {
            Text("今天 \(Formatters.steps(selected)) 步").font(.themeFootnote)
        } else if !open {
            Text("选目标").font(.themeFootnote)
        }
    }

    private func stackedChoices(selected: Int?) -> some View {
        VStack { choices(selected: selected, singleLine: false) }
    }

    private func choices(selected: Int?, singleLine: Bool) -> some View {
        ForEach(MorningPlan.allCases) { plan in
            let goal = plan.goal(state.dailyStepGoal)
            Button {
                choose(plan)
                expanded = false
            } label: {
                VStack(spacing: 4) {
                    Text(plan.rawValue).font(.themeFootnote)
                    Text("\(Formatters.steps(goal)) 步").font(.themeFootnote.weight(.semibold))
                }
                .fixedSize(horizontal: singleLine, vertical: true)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    Color.themeAccent.opacity(selected == goal ? 0.24 : 0.08),
                    in: RoundedRectangle(cornerRadius: 12))
            }
            .accessibilityIdentifier("morning." + plan.rawValue)
        }
    }
}
