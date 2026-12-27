import SwiftUI
import MapKit
import SceneKit

struct Flying: Identifiable {
    let id, call, type: String
    let lat, lon, track: Double
    let speed, altitude: Int
    var coord: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }

    var kind: String {
        let cargo = ["FDX","UPS","GTI","CLX","BOX","GEC","MPH","ABX","ATN","CKS","TAY","BCS","DHK","FPO","CKK","CAO","MSX","ICV","NPT"]
        let jets = ["C25","C5","C68","C70","GLF","GLEX","GL5T","GL7T","CL30","CL35","CL60","E50P","E55P","F2TH","FA","F900","LJ","H25B","PC24","HDJT","SF50"]
        if cargo.contains(String(call.prefix(3))) { return "Cargo" }
        if jets.contains(where: { type.hasPrefix($0) }) { return "Jet privé / d’affaires" }
        if call.range(of: "^[A-Z]{3}[0-9]", options: .regularExpression) != nil { return "Avion de ligne" }
        return "Aviation privée ou autre"
    }
    var color: Color { kind == "Cargo" ? .orange : kind.hasPrefix("Jet") ? .purple : .cyan }

    static func around(_ c: CLLocationCoordinate2D) async -> [Flying]? {
        guard let root = try? await PlaneService.json("https://api.adsb.lol/v2/lat/\(c.latitude)/lon/\(c.longitude)/dist/100"),
              let all = root["ac"] as? [[String: Any]] else { return nil }
        return Array(all.compactMap { a -> Flying? in
            guard let hex = a["hex"] as? String, let lat = a["lat"] as? Double, let lon = a["lon"] as? Double,
                  let alt = a["alt_baro"] as? NSNumber, ((a["dbFlags"] as? Int ?? 0) & 1) == 0 else { return nil }
            let call = (a["flight"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            return Flying(id: hex, call: call.isEmpty ? (a["r"] as? String ?? hex) : call, type: a["t"] as? String ?? "",
                          lat: lat, lon: lon, track: (a["track"] as? NSNumber)?.doubleValue ?? 0,
                          speed: Int(((a["gs"] as? NSNumber)?.doubleValue ?? 0) * 1.852),
                          altitude: Int(alt.doubleValue * 0.3048))
        }.prefix(80))
    }
}

struct LiveView: View {
    @State private var planes: [Flying] = []
    @State private var selected: Flying?
    @State private var list = false
    @State private var center = CLLocationCoordinate2D(latitude: 45.73, longitude: 5.08)
    @State private var camera = MapCameraPosition.userLocation(fallback: .region(.init(
        center: .init(latitude: 45.73, longitude: 5.08), span: .init(latitudeDelta: 3, longitudeDelta: 3))))

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(planes) { p in
                Annotation(p.call, coordinate: p.coord) {
                    Image(systemName: "airplane").font(.title2).foregroundStyle(p.color)
                        .rotationEffect(.degrees(p.track - 90))
                        .padding(8).contentShape(Rectangle())
                        .onTapGesture { selected = p }
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .onMapCameraChange(frequency: .onEnd) { center = $0.region.center }
        .safeAreaInset(edge: .bottom) {
            Button("Liste des avions (\(planes.count))") { list = true }.buttonStyle(BigButton()).padding()
        }
        .task {
            while !Task.isCancelled {
                if let new = await Flying.around(center) {
                    withAnimation(.linear(duration: 2)) { planes = new }
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .sheet(item: $selected) { PlaneSheet(plane: $0) }
        .sheet(isPresented: $list) {
            NavigationStack {
                List(planes) { p in
                    NavigationLink("\(p.call) · \(p.type) · \(p.kind)") { PlaneSheet(plane: p) }
                }.navigationTitle("En vol")
            }
        }
    }
}

struct PlaneSheet: View {
    let plane: Flying
    @State private var model = "Chargement…"
    @State private var owner = "–"
    @State private var airline: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SceneView(scene: scene(), options: [.allowsCameraControl, .autoenablesDefaultLighting])
                    .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 24))
                Text(model).font(.title2.bold()).multilineTextAlignment(.center)
                Text(plane.kind).foregroundStyle(plane.color)
                row("Vol", plane.call)
                if let airline { row("Compagnie", airline) }
                row("Propriétaire enregistré", owner)
                row("Vitesse", "\(plane.speed) km/h")
                row("Altitude", "\(plane.altitude) m")
            }.padding()
        }
        .background(Sky())
        .presentationDetents([.large])
        .task {
            let root = try? await PlaneService.json("https://api.adsbdb.com/v0/aircraft/\(plane.id)?callsign=\(plane.call)")
            let info = root?["response"] as? [String: Any]
            let craft = info?["aircraft"] as? [String: Any]
            let name = [craft?["manufacturer"] as? String, craft?["type"] as? String].compactMap { $0 }.joined(separator: " ")
            model = name.isEmpty ? (plane.type.isEmpty ? "Modèle inconnu" : plane.type) : name
            owner = craft?["registered_owner"] as? String ?? "Inconnu"
            airline = ((info?["flightroute"] as? [String: Any])?["airline"] as? [String: Any])?["name"] as? String
        }
    }
    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label).opacity(0.6); Spacer(); Text(value).bold() }.glass()
    }
    private func scene() -> SCNScene {
        let scene = SCNScene(), plane3d = SCNNode()
        scene.background.contents = UIColor(red: 0.05, green: 0.15, blue: 0.3, alpha: 1)
        func add(_ g: SCNGeometry, _ x: Float, _ y: Float, _ z: Float, color: UIColor = .white, tilt: Bool = false) {
            g.firstMaterial?.diffuse.contents = color
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(x, y, z)
            if tilt { n.eulerAngles.x = .pi / 2 }
            plane3d.addChildNode(n)
        }
        let paint = UIColor(plane.color)
        let jet = plane.kind.hasPrefix("Jet")
        add(SCNCapsule(capRadius: 0.35, height: 5), 0, 0, 0, tilt: true)
        add(SCNBox(width: 5.5, height: 0.1, length: 0.8, chamferRadius: 0.05), 0, -0.1, 0)
        add(SCNBox(width: 2, height: 0.08, length: 0.5, chamferRadius: 0.04), 0, 0.1, -2.1)
        add(SCNBox(width: 0.1, height: 1.2, length: 0.6, chamferRadius: 0.04), 0, 0.75, -2.1, color: paint)
        let four = ["B74", "A34", "A38"].contains { plane.type.hasPrefix($0) }
        let engines: [Float] = four ? [-2, -1.1, 1.1, 2] : jet ? [-0.55, 0.55] : [-1.3, 1.3]
        for x in engines {
            add(SCNCylinder(radius: 0.22, height: 0.8), x, jet ? 0.15 : -0.35, jet ? -1.3 : 0.25, color: paint, tilt: true)
        }
        plane3d.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 9)))
        scene.rootNode.addChildNode(plane3d)
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.position = SCNVector3(0, 3, 8)
        cam.eulerAngles.x = -0.35
        scene.rootNode.addChildNode(cam)
        return scene
    }
}
