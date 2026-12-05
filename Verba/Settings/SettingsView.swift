import SwiftUI

struct SettingsView: View {
    let services: AppServices

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView()
            }
            Tab("Models", systemImage: "cpu") {
                ModelsSettingsView(services: services)
            }
            Tab("History", systemImage: "clock.arrow.circlepath") {
                Text("History")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 560, minHeight: 420)
    }
}

struct GeneralSettingsView: View {
    var body: some View {
        Form {
            Section {
                Button("Quit Verba") {
                    NSApp.terminate(nil)
                }
            }
        }
        .formStyle(.grouped)
    }
}

