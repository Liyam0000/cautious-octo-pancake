import SwiftUI
import WidgetKit

@main
struct AvionApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                RadarView().tabItem { Label("Radar", systemImage: "dot.radiowaves.left.and.right") }
                LiveView().tabItem { Label("En vol", systemImage: "airplane") }
                QuizMenu().tabItem { Label("Quiz", systemImage: "gamecontroller.fill") }
                ExploreView().tabItem { Label("Aéroports", systemImage: "globe.europe.africa.fill") }
            }
            .tint(.cyan)
            .preferredColorScheme(.dark)
        }
    }
}

struct Sky: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.06, green: 0.2, blue: 0.42), Color(red: 0.01, green: 0.03, blue: 0.1)],
                       startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

struct BigButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(16)
            .background(LinearGradient(colors: [.cyan.opacity(0.85), .blue], startPoint: .leading, endPoint: .trailing), in: Capsule())
            .shadow(color: .blue.opacity(0.5), radius: 10, y: 5)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

extension View {
    func glass() -> some View {
        padding().frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

struct RadarView: View {
    @State private var result: Result<Plane, Error>?
    @State private var locator = Locator()
    @AppStorage("alerte") private var alerte = false
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Avion le plus proche").font(.largeTitle.bold())
                if let result { PlaneView(result: result, card: true) } else { ProgressView().glass() }
                Toggle(isOn: $alerte) { Label("Alerte à moins d’1 km", systemImage: "bell.badge.fill") }.glass()
                Button("Actualiser") { Task { await refresh() } }.buttonStyle(BigButton())
                Label("Widget : écran d’accueil ou écran verrouillé", systemImage: "square.grid.2x2.fill")
                    .font(.footnote).glass()
            }
            .padding()
        }
        .background(Sky())
        .onChange(of: alerte, initial: true) { _, on in
            if on { Radar.shared.start() } else { Radar.shared.stop() }
        }
        .task {
            locator.askPermission()
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
    private func refresh() async {
        let new = await PlaneService.load(locator)
        withAnimation(.smooth) { result = new }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
