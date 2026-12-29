import SwiftUI
import AVFoundation

@MainActor private final class RoomSounds: ObservableObject {
    private var metal: AVAudioPlayer?
    private var fire: AVAudioPlayer?

    private func player(_ name: String) -> AVAudioPlayer? {
        guard let url = RoomAssets.bundle.url(forResource: name, withExtension: "wav", subdirectory: "Resources") else { return nil }
        return try? AVAudioPlayer(contentsOf: url)
    }

    func clink() {
        if metal == nil { metal = player("armor-clink") }
        metal?.currentTime = 0
        metal?.volume = 0.38
        metal?.play()
    }

    func crackle(_ volume: Float) {
        guard volume > 0 else { fire?.pause(); return }
        if fire == nil { fire = player("hearth-crackle") }
        fire?.numberOfLoops = -1
        fire?.volume = volume
        if fire?.isPlaying == false { fire?.play() }
    }
}

// Coordinates are measured on the half-resolution room artwork.
struct RoomObjects: View {
    let image: NSImage
    let hints: Bool
    let circleCount: Int
    @Binding var sky: NightSky
    let shower: Date?
    let announce: (String) -> Void
    @State private var sweep: Date?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var sounds = RoomSounds()
    @State private var out: Set<Int> = []
    @State private var nod = false
    @State private var heat = 1
    @State private var volume: Int?
    private let candles: [CGPoint] = [.init(x: 71,y: 53), .init(x: 616,y: 76),
        .init(x: 928,y: 77), .init(x: 932,y: 221), .init(x: 1253,y: 197)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            if sky != .clear || shower != nil {
                WindowWeather(sky: sky, shower: shower, reduced: reduced)
            }
            if let sweep {
                WindowSweep(start: sweep)
                    .id(sweep)
                    .task {
                        do { try await Task.sleep(for: .seconds(1.25)) } catch { return }
                        if self.sweep == sweep { self.sweep = nil }
                    }
            }
            Button { sky = sky.next } label: {
                Rectangle().fill(Color.cyan.opacity(hints ? 0.045 : 0.001)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("窗外 · " + sky.rawValue)
            .accessibilityHint("切换到" + sky.next.rawValue)
            .frame(width: 202, height: 276)
            .contextMenu {
                ForEach(NightSky.allCases, id: \.self) { mode in
                    Button { sky = mode } label: {
                        if mode == sky { Label(mode.rawValue,systemImage:"checkmark") } else { Text(mode.rawValue) }
                    }
                }
            }
            .position(x: 774, y: 250)
            Color.black.opacity(Double(out.count) * 0.045 + (heat == 0 ? 0.08 : 0))
                .allowsHitTesting(false)
            ForEach(candles.indices, id: \.self) { i in
                let p = candles[i]
                CandleFlame(extinguished: out.contains(i))
                    .position(p).allowsHitTesting(false)
                RoomHotspot(title: out.contains(i) ? "点亮蜡烛" : "熄灭蜡烛", subtitle: "点击切换烛光", hints: hints) {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        if out.contains(i) { out.remove(i) } else { out.insert(i) }
                    }
                }
                .frame(width: 38, height: 58).position(x: p.x, y: p.y+10)
            }
            Hearth(heat: heat, reduced: reduced)
                .frame(width: 180, height: 188).position(x: 1081, y: 466)
                .allowsHitTesting(false)
            RoomHotspot(title: ["小火","炉火","旺火"][heat], subtitle: "点击调节火势，右键调节声音", hints: hints) {
                withAnimation(.easeInOut(duration: 0.45)) { heat = (heat+1)%3 }
                updateFire()
            }
            .frame(width: 150, height: 145)
            .contextMenu {
                Button(out.count == candles.count ? "点亮全部蜡烛" : "熄灭全部蜡烛") {
                    setCandles(lit: out.count == candles.count)
                }
                Divider()
                ForEach(0..<4) { i in
                    Button {
                        volume = i
                        updateFire()
                    } label: {
                        let name = ["静音","轻声","响亮","随火势变化"][i]
                        if volume == i { Label(name, systemImage: "checkmark") } else { Text(name) }
                    }
                }
            }
            .position(x: 1080, y: 478)
            if nod {
                Ellipse().fill(Color.wood).frame(width: 60, height: 87)
                    .position(x: 57, y: 572).allowsHitTesting(false)
            }
            RoomBackdrop(image:image).frame(width: 1264, height: 840)
                .offset(x: 575, y: -152)
                .frame(width: 70, height: 96)
                .mask(RoundedRectangle(cornerRadius: 26).blur(radius: 2))
                .rotationEffect(.degrees(nod && !reduced ? -10 : 0), anchor: .bottom)
                .animation(.spring(response: 0.21, dampingFraction: 0.53), value: nod)
                .position(x: 57, y: 572).allowsHitTesting(false)
            Capsule().fill(.orange).frame(width: 42, height: 4)
                .shadow(color: .orange, radius: 6).blur(radius: 1)
                .opacity(nod ? 0.94 : 0).offset(x: nod && !reduced ? -9 : 0)
                .animation(.easeOut(duration: 0.17), value: nod)
                .position(x: 60, y: 568).allowsHitTesting(false)
            StudyLight(reduced:reduced)
            Group {
                RoomHotspot(title: "唤醒盔甲", subtitle: "轻敲胸甲", hints: hints, action: awaken)
                    .frame(width: 138, height: 272).position(x: 76, y: 336)
                RoomHotspot(title: "唤醒盔甲", subtitle: "轻敲头盔", hints: false, action: awaken)
                    .frame(width: 86, height: 105).position(x: 57, y: 572)
            }
        }
        .onChange(of: circleCount) { _, _ in
            setCandles(lit: !out.isEmpty)
        }
        .onChange(of: sky) { _, next in
            if !reduced { sweep = Date() }
            announce("窗外 · " + next.rawValue)
        }
        .onDisappear { sounds.crackle(0) }
    }

    private func setCandles(lit: Bool) {
        withAnimation(.easeInOut(duration: 0.35)) { out = lit ? [] : Set(candles.indices) }
        announce(lit ? "点亮全部蜡烛" : "熄灭全部蜡烛")
    }

    private func updateFire() {
        let levels: [Float] = [0, 0.24, 0.60, [0.12, 0.32, 0.56][heat]]
        sounds.crackle(levels[volume ?? 3])
    }

    private func awaken() {
        guard !nod else { return }
        nod = true
        sounds.clink()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            nod = false
        }
    }
}

private struct CandleFlame: View {
    let extinguished: Bool
    var body: some View {
        if extinguished {
            ZStack {
                Circle().fill(RadialGradient(colors: [.black.opacity(0.86), .clear], center: .center, startRadius: 5, endRadius: 34))
                Ellipse().fill(Color.wood).frame(width: 13, height: 24).blur(radius: 2).offset(y: -4)
                Capsule().fill(.black).frame(width: 1.4, height: 5).offset(y: 5)
            }.frame(width: 70, height: 70)
        } else {
            Circle().fill(RadialGradient(colors: [.orange.opacity(0.23), .clear],
                                         center: .center, startRadius: 0, endRadius: 42))
                .frame(width: 86, height: 86).blendMode(.screen)
        }
    }
}

private struct Hearth: View {
    let heat: Int
    let reduced: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/24, paused: reduced)) { clock in
            let t = clock.date.timeIntervalSinceReferenceDate
            let pulse = sin(t*7)*0.08 + sin(t*11)*0.04
            ZStack {
                if heat == 0 {
                    Ellipse().fill(Color(red: 0.13, green: 0.05, blue: 0.01).opacity(0.93))
                        .frame(width: 134, height: 131).blur(radius: 10).offset(y: -7)
                }
                Canvas { context, _ in
                    let strength = [0.34, 0.72, 1.1][heat]
                    let glow = Gradient(colors: [.orange.opacity(0.46+pulse), .clear])
                    context.fill(Path(ellipseIn: CGRect(x: 0,y: 16,width: 180,height: 180)),
                        with: .radialGradient(glow,center: CGPoint(x: 90,y: 135),startRadius: 0,endRadius: 86))
                    for i in 0..<13 {
                        let x = 48 + Double(i)*7
                        let phase = t*5 + Double(i)*17
                        let length = (96-abs(x-90)*1.5)*(1+sin(phase)*0.22)*strength
                        let bend = sin(phase*0.6)*9
                        var path = Path()
                        path.move(to: CGPoint(x:x-9,y:146))
                        path.addCurve(to: CGPoint(x:x+bend,y:146-length), control1: CGPoint(x:x-19,y:128), control2: CGPoint(x:x+7,y:150-length*0.7))
                        path.addCurve(to: CGPoint(x:x+9,y:146), control1: CGPoint(x:x+16,y:152-length*0.5), control2: CGPoint(x:x+4,y:128))
                        context.fill(path, with: .linearGradient(Gradient(colors: [.yellow.opacity(0.55),.orange.opacity(0.36),.red.opacity(0.02)]),startPoint: CGPoint(x:x,y:146),endPoint: CGPoint(x:x,y:146-length)))
                    }
                    for i in 0..<(heat+1)*6 {
                        let age = (t*0.57+Double(i)*0.618).truncatingRemainder(dividingBy: 1)
                        let x = 90+sin(Double(i)*28)*43+sin(age*9+Double(i))*9
                        let y = 145-age*132*strength
                        context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:1.4,height:2.6)),with:.color(.yellow.opacity(1-age)))
                    }
                }
                .mask(LinearGradient(stops: [.init(color: .white, location: 0.62),
                                             .init(color: .clear, location: 0.78)],
                                     startPoint: .top, endPoint: .bottom))
                .blendMode(.screen)
            }
        }
    }
}
