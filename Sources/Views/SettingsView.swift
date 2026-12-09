import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var botVM: BotViewModel
    @EnvironmentObject var player: AudioPlayerManager

    var body: some View {
        NavigationStack {
            Form {
                Section("Playback") {
                    Toggle("Autoplay (ចាក់បន្តស្វ័យប្រវត្តិ)", isOn: $player.isAutoplayEnabled)
                        .tint(AppTheme.neonCyan)
                }

                Section("Bot Backend Server (Render / Railway)") {
                    TextField("https://your-render-app.onrender.com", text: $botVM.backendURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    Text("ដាក់ URL របស់ Backend server ដែលបាន Deploy ពីថត backend/ ដើម្បីទាញ Audio ពីគ្រប់ Platform ដោយឥតគិតថ្លៃ។")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("App Info") {
                    LabeledContent("Version", value: "1.0.0")
                    LabeledContent("Target", value: "iOS 16.0+ (All iPhones)")
                    LabeledContent("Background Audio", value: "Enabled")
                }
            }
            .navigationTitle("Settings")
            .scrollContentBackground(.hidden)
            .background(AppBackgroundView())
        }
    }
}
