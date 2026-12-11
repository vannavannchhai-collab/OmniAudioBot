import SwiftUI

struct ContentView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var botVM: BotViewModel

    @State private var selectedTab: Int = 0
    @State private var showFullPlayer: Bool = false

    private let tabs: [(title: String, icon: String)] = [
        ("Discover", "waveform.and.magnifyingglass"),
        ("Library", "music.note.list"),
        ("Settings", "gearshape.fill")
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                BotSearchView()
                    .tag(0)
                    .toolbar(.hidden, for: .tabBar)

                LibraryView()
                    .tag(1)
                    .toolbar(.hidden, for: .tabBar)

                SettingsView()
                    .tag(2)
                    .toolbar(.hidden, for: .tabBar)
            }

            VStack(spacing: 10) {
                if let track = player.currentTrack {
                    MiniPlayerBar(track: track) {
                        showFullPlayer = true
                    }
                    .padding(.horizontal, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                floatingTabBar
                    .padding(.horizontal, 20)
            }
            .padding(.bottom, 6)
        }
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $showFullPlayer) {
            FullPlayerView()
                .environmentObject(player)
        }
    }

    private var floatingTabBar: some View {
        HStack(spacing: 6) {
            ForEach(0..<tabs.count, id: \.self) { index in
                let isSelected = selectedTab == index
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = index
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tabs[index].icon)
                            .font(.system(size: 15, weight: .semibold))
                        if isSelected {
                            Text(tabs[index].title)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        Group {
                            if isSelected {
                                AppTheme.primaryGradient
                            } else {
                                Color.clear
                            }
                        }
                    )
                    .foregroundColor(isSelected ? .black : AppTheme.textSecondary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial)
        .background(AppTheme.bgCard.opacity(0.75))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(AppTheme.borderGradient, lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
    }
}
