import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView()
            }
            Tab("Models", systemImage: "cpu") {
                Text("Models")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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

#Preview {
    SettingsView()
}
