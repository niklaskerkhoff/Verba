import SwiftUI

struct SettingsView: View {
    let services: AppServices

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettingsView(services: services)
            }
            Tab("Models", systemImage: "cpu") {
                ModelsSettingsView(services: services)
            }
            Tab("History", systemImage: "clock.arrow.circlepath") {
                HistorySettingsView(services: services)
            }
        }
        .frame(minWidth: 600, minHeight: 480)
    }
}
