import SwiftUI

enum NightSky: String, CaseIterable {
    case clear = "晴夜", rain = "雨夜", snow = "雪夜", stars = "流星夜"
    var next: Self {
        let modes = Self.allCases
        return modes[(modes.firstIndex(of: self)! + 1) % modes.count]
    }
}

struct WindowPanes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (left,right,top) in [(72.0,194.0,242.0),(217,346,222),(371,481,244)] {
            let center = (left+right)/2
            path.move(to: CGPoint(x:left,y:389))
            path.addQuadCurve(to: CGPoint(x:center,y:top), control: CGPoint(x:left,y:top+50))
            path.addQuadCurve(to: CGPoint(x:right,y:389), control: CGPoint(x:right,y:top+50))
            let bottom: CGFloat = left == 217 ? 776 : 871
            path.addLine(to: CGPoint(x:right,y:bottom))
            if left == 371 {
                path.addLine(to: CGPoint(x:459,y:bottom))
                path.addLine(to: CGPoint(x:470,y:790))
                path.addLine(to: CGPoint(x:371,y:790))
            }
            path.addLine(to: CGPoint(x:left,y:bottom))
            path.closeSubpath()
        }
        return path
    }
}

struct WindowWeather: View {
    let sky: NightSky
    let shower: Date?
    let reduced: Bool
    private func unit(_ x: Double) -> Double { x - floor(x) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: reduced)) { clock in
            Canvas { ctx, size in
                let t = reduced ? 4.0 : clock.date.timeIntervalSinceReferenceDate
                ctx.clip(to: WindowPanes().path(in: CGRect(origin: .zero, size: size)))
                if sky == .rain || sky == .snow {
                    let rain = sky == .rain
                    let tint = rain ? Color.indigo.opacity(0.19) : Color.cyan.opacity(0.09)
                    ctx.fill(Path(CGRect(origin:.zero,size:size)), with:.color(tint))
                    for i in 0..<(rain ? 260 : 180) {
                        let n = Double(i)
                        let depth = unit(n*0.754877)
                        let speed = (rain ? 1.06 : 0.075)*(0.65+depth)
                        let phase = unit(t*speed+n*0.618034)
                        let y = 200+phase*710
                        let drift = rain ? -phase*128 : sin(t*1.4+n)*18
                        let x = 54+unit(n*0.41421)*570+drift
                        let color = Color.white.opacity((rain ? 0.14 : 0.32)+depth*0.46)
                        if rain {
                            let length = 11+depth*26
                            var line = Path()
                            line.move(to: CGPoint(x:x,y:y))
                            line.addLine(to: CGPoint(x:x+length*0.18,y:y-length))
                            ctx.stroke(line,with:.color(color),lineWidth:0.6+depth)
                        } else {
                            let r = 1.2+depth*3.6
                            ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:r,height:r)),with:.color(color))
                        }
                    }
                }
                if sky == .stars || shower != nil {
                    let elapsed = shower.map { clock.date.timeIntervalSince($0) } ?? 0
                    for i in 0..<(shower == nil ? 3 : 16) {
                        let n = Double(i)
                        let phase = reduced ? unit(n*0.31)+0.2 : (shower == nil ? unit(t/4.5+n/3)*4.5 : elapsed-n*0.18)
                        guard phase >= 0, phase <= 1.2 else { continue }
                        let p = CGPoint(x:472-unit(n*0.38)*140-phase*285,y:210+unit(n*0.71)*240+phase*212)
                        let tail = CGPoint(x:p.x+104,y:p.y-77)
                        var ray = Path()
                        ray.move(to:p); ray.addLine(to:tail)
                        ctx.stroke(ray,with:.linearGradient(Gradient(colors:[.white,.cyan.opacity(0.5),.clear]),startPoint:p,endPoint:tail),lineWidth:2.3)
                        ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(.white))
                    }
                }
            }
        }
        .frame(width: 566, height: 900)
        .scaleEffect(0.5).position(x:776.5,y:225).allowsHitTesting(false)
    }
}

// A short wave of moonlight confined to the panes. Removed after one pass.
struct WindowSweep: View {
    let start: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30)) { clock in
            Canvas { ctx, size in
                let t = min(1, max(0, clock.date.timeIntervalSince(start)/1.2))
                let center = CGPoint(x:420,y:411)
                let radius = 700 * t
                ctx.clip(to: WindowPanes().path(in: CGRect(origin:.zero,size:size)))
                ctx.opacity = sin(.pi * t)
                let glow = Gradient(colors:[.clear, .cyan.opacity(0.24), .white.opacity(0.56), .clear])
                ctx.fill(Path(CGRect(origin:.zero,size:size)),with:.radialGradient(glow,center:center,startRadius:max(0,radius-150),endRadius:radius+40))
                for i in 0..<96 {
                    let angle = Double(i)*2.4
                    let r = radius - Double(i*37%125)
                    let x = center.x + cos(angle)*r
                    let y = center.y + sin(angle)*r
                    let length = 3 + Double(i%6)
                    ctx.fill(Path(ellipseIn:CGRect(x:x-1,y:y-length,width:2,height:2*length)),with:.color(.cream))
                    ctx.fill(Path(ellipseIn:CGRect(x:x-length,y:y-1,width:2*length,height:2)),with:.color(.white))
                }
            }
        }
        .frame(width:566,height:900).scaleEffect(0.5).position(x:776.5,y:225)
        .allowsHitTesting(false)
    }
}

struct SpellInscription: Identifiable {
    let id = UUID()
    let text: String
}

struct SpellLettering: View {
    let spell: SpellInscription
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var visible = false
    @State private var fading = false

    var body: some View {
        Text("✧  " + spell.text + "  ✧")
            .font(.custom("STKaiti", size: 33)).tracking(4)
            .foregroundStyle(LinearGradient(colors: [.white, Color.cream, Color.gold], startPoint: .top, endPoint: .bottom))
            .shadow(color: .black, radius: 3, y: 2)
            .shadow(color: .orange.opacity(0.85), radius: 7)
            .shadow(color: .orange.opacity(0.55), radius: 15)
            .opacity(visible && !fading ? 1 : 0)
            .offset(y: reduced ? 0 : (fading ? -15 : (visible ? 0 : 9)))
            .accessibilityLabel(spell.text)
            .task {
                withAnimation(.easeOut(duration: 0.28)) { visible = true }
                do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
                withAnimation(.easeIn(duration: 0.56)) { fading = true }
            }
    }
}
