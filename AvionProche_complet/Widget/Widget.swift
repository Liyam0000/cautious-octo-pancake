import WidgetKit
import SwiftUI
import AppIntents

struct Entry: TimelineEntry {
    let date: Date
    let result: Result<Plane, Error>
}

struct Refresh: AppIntent {
    static var title: LocalizedStringResource = "Actualiser"
    func perform() async throws -> some IntentResult { .result() }
}

struct Provider: TimelineProvider {
    let sample = Entry(date: .now, result: .success(Plane(name: "Airbus A320", airline: "Air France", flight: "AFR123", meters: 8200, altitude: 10500, speed: 830)))
    func placeholder(in context: Context) -> Entry { sample }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(sample) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task { @MainActor in
            let result = await PlaneService.load(Locator())
            completion(Timeline(entries: [Entry(date: .now, result: result)],
                                policy: .after(.now.addingTimeInterval(900))))
        }
    }
}

@main
struct AvionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "avion", provider: Provider()) { e in
            WidgetBody(result: e.result)
        }
        .configurationDisplayName("Avion le plus proche")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
    }
}

struct WidgetBody: View {
    @Environment(\.widgetFamily) var family
    let result: Result<Plane, Error>
    var body: some View {
        if family == .accessoryRectangular {
            VStack(alignment: .leading) {
                switch result {
                case .success(let p):
                    Text("✈︎ \(p.flight) · \(p.distance)").font(.headline)
                    Text(p.airline)
                    Text(p.name)
                case .failure(let e):
                    Text(e.localizedDescription)
                }
            }
            .font(.caption).lineLimit(1)
            .containerBackground(.clear, for: .widget)
        } else {
            PlaneView(result: result)
                .overlay(alignment: .topTrailing) {
                    Button(intent: Refresh()) { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
                }
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(white: 0.38), Color(white: 0.18)], startPoint: .top, endPoint: .bottom)
                }
        }
    }
}
