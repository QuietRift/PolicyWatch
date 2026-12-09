import SwiftUI
import UserNotifications

/// Profile, laid out like the Lo-Fi wireframe. Phase 21: it opens from the avatar on
/// Dashboard instead of having its own tab, so it shows a back button.
/// Reminder settings and scheduling are unchanged from Phase 7.
struct Preferences: View {
    @AppStorage("reminder.place") private var place = "All jurisdictions"
    @AppStorage("reminder.focus") private var focus = "Policy activity"
    @AppStorage("reminder.cadence") private var cadence = Cadence.off
    @State private var feedback = ""
    @State private var saving = false
    @State private var denied = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    LoFiPlaceholder(size: 64, circle: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your profile")
                            .font(.title3.bold())
                            .foregroundStyle(LoFi.ink)
                        Text(place + " · stored on this device")
                            .font(.footnote)
                            .foregroundStyle(LoFi.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Jurisdiction") {
                Picker("Area", selection: $place) {
                    ForEach(ReminderPlan.jurisdictions, id: \.self) { Text($0) }
                }
            }
            Section {
                Picker("Frequency", selection: $cadence) {
                    ForEach(Cadence.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                Button(saving ? "Applying…" : "Apply reminder") {
                    Task { await apply() }
                }
                .disabled(saving)
                .foregroundStyle(LoFi.ink)
                if !feedback.isEmpty {
                    Text(feedback)
                        .foregroundStyle(LoFi.secondary)
                    if denied {
                        Button("Open Settings") { openSettings() }
                            .foregroundStyle(LoFi.ink)
                    }
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("Daily at 9 AM, or Mondays at 9 AM, local time. A reminder invites you to "
                    + "review. It does not report that anything happened.")
            }
            Section("Focus") {
                LoFiChipPicker(options: ReminderPlan.focuses, selection: $focus) { $0 }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
            }
            Section {
                NavigationLink("Open local workspace") {
                    Workspace()
                }
            } header: {
                Text("Organization")
            } footer: {
                Text("For organizations: assign watched policies to reviewers and export a "
                    + "review brief.")
            }
#if DEBUG
            Section {
                NavigationLink("City directory (test)") {
                    CityDirectoryScreen()
                }
            } header: {
                Text("Developer")
            } footer: {
                Text("Debug builds only. Michigan local governments from the .gov registry.")
            }
#endif
        }
        .scrollContentBackground(.hidden)
        .background(LoFi.background)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func apply() async {
        saving = true
        defer { saving = false }
        let center = UNUserNotificationCenter.current()
        let plan = ReminderPlan(place: place, focus: focus, cadence: cadence)
        center.removePendingNotificationRequests(withIdentifiers: [ReminderPlan.identifier])
        guard let components = plan.dateComponents else {
            denied = false
            feedback = plan.confirmation
            return
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else {
                denied = true
                feedback = "Notifications are off for Policy Watch. Allow them in Settings to "
                    + "use reminders."
                return
            }
            denied = false
            let content = UNMutableNotificationContent()
            content.title = "Your Policy Watch reminder"
            content.body = plan.message
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: ReminderPlan.identifier,
                content: content,
                trigger: trigger
            )
            try await center.add(request)
            feedback = plan.confirmation
        } catch {
            feedback = "Could not apply the reminder. Try again."
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
