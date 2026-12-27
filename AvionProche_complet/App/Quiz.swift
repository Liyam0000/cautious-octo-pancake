import SwiftUI
import MapKit

struct Airport: Identifiable {
    let code, name, city: String
    let lat, lon: Double
    let big: Bool
    var id: String { code }
    var coord: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    static let all: [Airport] = {
        guard let url = Bundle.main.url(forResource: "airports", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap {
            let f = $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard f.count == 6, let lat = Double(f[3]), let lon = Double(f[4]) else { return nil }
            return Airport(code: f[0], name: f[1], city: f[2], lat: lat, lon: lon, big: f[5] == "1")
        }
    }()
}

let famous: Set = ["LYS","CDG","ORY","NCE","MRS","TLS","BOD","NTE","LHR","AMS","FRA","MAD","BCN","FCO","LIS","GVA","IST","DXB","JFK","LAX","YUL","GRU","JNB","CMN","HND","SIN","SYD","RUN"]

struct QuizMenu: View {
    @AppStorage("niveau") private var level = 0
    @AppStorage("record") private var mapRecord = 0
    @AppStorage("recordCodes") private var codeRecord = 0
    var pool: [Airport] {
        Airport.all.filter { level == 2 || (level == 1 ? $0.big : famous.contains($0.code)) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Niveau", selection: $level) {
                        Text("Facile").tag(0); Text("Moyen").tag(1); Text("Expert").tag(2)
                    }.pickerStyle(.segmented)
                    card("Place l’aéroport", "Trouve-le sur la carte", "map.fill", mapRecord) { MapGame(pool: pool) }
                    card("Devine la ville", "À partir du code", "textformat.abc", codeRecord) { CodeGame(pool: pool) }
                }.padding()
            }
            .background(Sky())
            .navigationTitle("Quiz")
        }
    }
    private func card<V: View>(_ title: String, _ sub: String, _ icon: String, _ record: Int, @ViewBuilder to: @escaping () -> V) -> some View {
        NavigationLink(destination: to) {
            HStack(spacing: 16) {
                Image(systemName: icon).font(.largeTitle).foregroundStyle(.cyan).frame(width: 56)
                VStack(alignment: .leading) {
                    Text(title).font(.title3.bold())
                    Text(sub).font(.caption).opacity(0.7)
                    Label("Record \(record)", systemImage: "trophy.fill").font(.caption).foregroundStyle(.yellow)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }.foregroundStyle(.white).glass()
        }
    }
}

struct AirportMap: View {
    @Binding var camera: MapCameraPosition
    var guess: CLLocationCoordinate2D? = nil
    var answer: Airport? = nil
    var tap: (CLLocationCoordinate2D) -> Void = { _ in }
    @State private var visible: [Airport] = []
    var body: some View {
        MapReader { map in
            Map(position: $camera) {
                ForEach(visible) { a in
                    Annotation(a.name, coordinate: a.coord) {
                        Circle().fill(.cyan).frame(width: 8, height: 8).allowsHitTesting(false)
                    }
                }
                if let guess, let answer {
                    Marker("Toi", coordinate: guess).tint(.orange)
                    Marker(answer.name, systemImage: "airplane", coordinate: answer.coord).tint(.green)
                    MapPolyline(coordinates: [guess, answer.coord]).stroke(.white, lineWidth: 2)
                }
            }
            .mapStyle(.imagery)
            .onTapGesture { if let c = map.convert($0, from: .local) { tap(c) } }
            .onMapCameraChange(frequency: .onEnd) { context in
                let r = context.region
                // Les noms n'apparaissent qu'en zoomant
                visible = r.span.latitudeDelta > 8 ? [] : Array(Airport.all.lazy.filter {
                    abs($0.lat - r.center.latitude) < r.span.latitudeDelta / 2 &&
                    abs($0.lon - r.center.longitude) < r.span.longitudeDelta / 2
                }.prefix(30))
            }
        }
    }
}

let world = MapCameraPosition.region(.init(center: .init(latitude: 30, longitude: 5),
                                           span: .init(latitudeDelta: 120, longitudeDelta: 120)))

struct MapGame: View {
    let pool: [Airport]
    @State private var deck: [Airport] = []
    @State private var index = 0
    @State private var score = 0
    @State private var km = 0
    @State private var guess: CLLocationCoordinate2D?
    @State private var camera = world
    @AppStorage("record") private var record = 0
    var body: some View {
        let airport = index < deck.count ? deck[index] : nil
        AirportMap(camera: $camera, guess: guess, answer: airport) { c in
            guard guess == nil, let airport else { return }
            km = Int(CLLocation(latitude: c.latitude, longitude: c.longitude)
                .distance(from: CLLocation(latitude: airport.lat, longitude: airport.lon)) / 1000)
            withAnimation(.spring) { guess = c; score += max(0, 1000 - km / 2) }
            record = max(record, score)
        }
        .safeAreaInset(edge: .top) {
            VStack {
                if let airport {
                    Text("\(index + 1)/\(deck.count) · \(score) pts").font(.caption)
                    Text(airport.code).font(.system(size: 42, weight: .heavy, design: .rounded))
                    Text(guess == nil ? "Touche la carte" : "\(airport.name) : à \(km) km").multilineTextAlignment(.center)
                } else {
                    Text("Score : \(score) pts").font(.title.bold())
                }
            }.glass().padding(.horizontal)
        }
        .safeAreaInset(edge: .bottom) {
            if guess != nil || airport == nil {
                Button(airport == nil ? "Rejouer" : "Suivant") {
                    withAnimation(.smooth) {
                        if airport == nil { start() } else { index += 1; guess = nil; camera = world }
                    }
                }.buttonStyle(BigButton()).padding()
            }
        }
        .sensoryFeedback(.impact, trigger: guess != nil)
        .onAppear { if deck.isEmpty { start() } }
    }
    private func start() {
        deck = Array(pool.shuffled().prefix(10)); index = 0; score = 0; guess = nil; camera = world
    }
}

struct CodeGame: View {
    let pool: [Airport]
    @State private var choices: [Airport] = []
    @State private var answer: Airport?
    @State private var picked: String?
    @State private var streak = 0
    @AppStorage("recordCodes") private var record = 0
    var body: some View {
        VStack(spacing: 14) {
            Label("Série : \(streak)", systemImage: "flame.fill").foregroundStyle(.orange)
            Text(answer?.code ?? "").font(.system(size: 80, weight: .heavy, design: .rounded))
            ForEach(choices) { a in
                Button {
                    guard picked == nil else { return }
                    picked = a.code
                    streak = a.code == answer?.code ? streak + 1 : 0
                    record = max(record, streak)
                } label: {
                    Text("\(a.city) · \(a.name)").lineLimit(2).glass()
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(color(a), lineWidth: 3))
                }.foregroundStyle(.white)
            }
            if picked != nil { Button("Suivant") { withAnimation { next() } }.buttonStyle(BigButton()) }
        }
        .padding()
        .frame(maxHeight: .infinity)
        .background(Sky())
        .sensoryFeedback(.selection, trigger: picked)
        .onAppear { if answer == nil { next() } }
    }
    private func color(_ a: Airport) -> Color {
        guard let picked else { return .clear }
        return a.code == answer?.code ? .green : (a.code == picked ? .red : .clear)
    }
    private func next() {
        choices = Array(pool.shuffled().prefix(4)); answer = choices.randomElement(); picked = nil
    }
}

struct ExploreView: View {
    @State private var search = ""
    var results: [Airport] {
        Array(Airport.all.lazy.filter {
            search.isEmpty || "\($0.code) \($0.name) \($0.city)".localizedStandardContains(search)
        }.prefix(60))
    }
    var body: some View {
        NavigationStack {
            List(results) { a in
                NavigationLink {
                    AirportDetail(airport: a)
                } label: {
                    HStack {
                        Text(a.code).font(.headline.monospaced()).foregroundStyle(.cyan).frame(width: 48)
                        VStack(alignment: .leading) { Text(a.name); Text(a.city).font(.caption).opacity(0.6) }
                    }
                }.listRowBackground(Color.white.opacity(0.07))
            }
            .scrollContentBackground(.hidden)
            .background(Sky())
            .searchable(text: $search, prompt: "Nom, ville ou code")
            .navigationTitle("\(Airport.all.count) aéroports")
        }
    }
}

struct AirportDetail: View {
    let airport: Airport
    @State private var camera = MapCameraPosition.automatic
    var body: some View {
        AirportMap(camera: $camera)
            .navigationTitle("\(airport.code) · \(airport.city)")
            .onAppear {
                camera = .camera(.init(centerCoordinate: airport.coord, distance: 8000))
            }
    }
}
