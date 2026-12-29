import SwiftUI

// The brass stand stays fixed. The two glass bulbs pivot on the side pins.
struct HourglassGlass: View {
    let session: FocusSession
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: session.isPaused || reduced)) { clock in
            let t = clock.date
            let u = reduced || session.isPaused ? 1 : min(1, max(0, t.timeIntervalSince(session.startedAt) / 0.88))
            let angle = (1 - u*u*(3-2*u)) * 180
            let fraction = session.sandFraction(at: t)
            ZStack {
                // Retain the original glass reflections, shading only the painted sand.
                GlassOutline().fill(LinearGradient(stops: [
                    .init(color: .clear, location: 0.13),
                    .init(color: .wood, location: 0.25),
                    .init(color: .wood, location: 0.46),
                    .init(color: .wood.opacity(0.35), location: 0.55),
                    .init(color: .wood, location: 0.76),
                    .init(color: .wood, location: 1)
                ], startPoint: .top, endPoint: .bottom))
                ForEach([0,1], id: \.self) { bulb in
                    let level = bulb == 0 ? fraction : 1 - fraction
                    Circle().fill(RadialGradient(colors: [.yellow.opacity(0.36), .orange.opacity(0.26), .clear],
                                                  center: .center, startRadius: 2, endRadius: 85))
                        .frame(width: 170, height: 170)
                        .opacity((session.isPaused ? 0.35 : 1) * (0.35 + level))
                        .offset(y: bulb == 0 ? -55 : 64).blendMode(.screen)
                }
                Canvas { context, size in
                    let glass = GlassOutline().path(in: CGRect(origin: .zero, size: size))
                    context.clip(to: glass)
                    let tint = Gradient(colors: [.black.opacity(0.72), .orange.opacity(0.06), .clear, .orange.opacity(0.08), .black.opacity(0.65)])
                    context.fill(glass, with: .linearGradient(tint,startPoint: CGPoint(x: 67,y: 0),endPoint: CGPoint(x: 157,y: 0)))
                    let top = 107 - 70 * pow(fraction, 0.40)
                    let bottom = 216 - 61 * pow(1-fraction, 0.72)
                    if fraction > 0 {
                        sand(&context, surface: top, floor: 109, mound: 0)
                    }
                    if fraction < 1 {
                        sand(&context, surface: bottom, floor: 224, mound: min(16,(216-bottom)*0.6))
                    }
                    if u == 1 && !session.isPaused && fraction > 0 {
                        let stream = CGRect(x:111.2,y:106,width:1.6,height:bottom-106-min(16,(216-bottom)*0.6))
                        context.drawLayer { beam in
                            beam.addFilter(.shadow(color: .orange, radius: 4))
                            beam.fill(Path(stream), with: .color(.cream))
                        }
                        if !reduced {
                            for i in 0..<11 {
                                let phase = (t.timeIntervalSinceReferenceDate*1.65+Double(i)/11).truncatingRemainder(dividingBy:1)
                                let y = 110 + phase*phase*(bottom-110-min(16,(216-bottom)*0.6))
                                context.fill(Path(ellipseIn: CGRect(x:110+sin(Double(i))*1.3,y:y,width:2,height:3)), with:.color(.cream))
                            }
                        }
                    }
                    for i in 0..<48 {
                        let x = 75 + Double((i*47)%74)
                        let y = 14 + Double((i*73)%202)
                        let r = i % 5 == 0 ? 1.5 : 0.7
                        context.fill(Path(ellipseIn: CGRect(x:x,y:y,width:r,height:r)), with:.color(.cream.opacity(0.75)))
                    }
                    context.stroke(glass,with:.color(.gold.opacity(0.42)),lineWidth:1.6)
                }
                .rotationEffect(.degrees(angle))
            }
        }
    }

    private func sand(_ context: inout GraphicsContext, surface: CGFloat, floor: CGFloat, mound: CGFloat) {
        let amber = Color(red: 0.94, green: 0.47, blue: 0.07)
        let gradient = Gradient(colors: [.wood, amber, Color(red:1,green:0.76,blue:0.35), amber, .wood])
        let body = Path(CGRect(x:65,y:surface,width:94,height:floor-surface))
        context.fill(body, with: .linearGradient(gradient, startPoint: CGPoint(x:65,y:surface),
                                                endPoint: CGPoint(x:159,y:surface+7)))
        context.fill(body, with: .linearGradient(Gradient(colors:[.clear, .wood.opacity(0.81)]),
                                               startPoint: CGPoint(x:112,y:surface),endPoint: CGPoint(x:112,y:floor)))
        let tip = CGPoint(x:112,y:surface-mound)
        var cap = Path()
        cap.move(to: CGPoint(x:65,y:surface))
        cap.addQuadCurve(to: CGPoint(x:159,y:surface),control: CGPoint(x:112,y:surface+13))
        cap.addLine(to: tip)
        cap.closeSubpath()
        context.drawLayer { light in
            light.addFilter(.shadow(color: .orange, radius: 7))
            light.fill(cap, with:.radialGradient(Gradient(colors:[.white,.yellow,amber]),center:tip,startRadius:1,endRadius:46))
            light.fill(Path(ellipseIn:CGRect(x:78,y:surface-2,width:68,height:6)),with:.color(.cream.opacity(0.5)))
        }
        for i in 0..<150 {
            let x = 67 + Double((i*i*31+i*547)%917)/10
            let y = surface + Double((i*i*71+i*331)%1543)/1543*(floor-surface)
            let color: Color = i.isMultiple(of: 3) ? .cream : .orange
            context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:1,height:1)),with:.color(color.opacity(0.34)))
        }
    }
}

private struct GlassOutline: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x:84,y:7))
        p.addCurve(to: CGPoint(x:108,y:112),control1: CGPoint(x:35,y:51),control2: CGPoint(x:108,y:86))
        p.addCurve(to: CGPoint(x:91,y:219),control1: CGPoint(x:108,y:143),control2: CGPoint(x:38,y:158))
        p.addQuadCurve(to: CGPoint(x:133,y:219),control: CGPoint(x:112,y:224))
        p.addCurve(to: CGPoint(x:116,y:112),control1: CGPoint(x:186,y:158),control2: CGPoint(x:116,y:143))
        p.addCurve(to: CGPoint(x:140,y:7),control1: CGPoint(x:116,y:86),control2: CGPoint(x:189,y:51))
        p.closeSubpath()
        return p
    }
}
