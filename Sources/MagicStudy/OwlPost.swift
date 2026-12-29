import SwiftUI

struct OwlPost: View {
    let record: FocusRecord
    let origin: CGPoint
    let destination: CGPoint
    let paper: NSImage
    let complete: (() -> Void)?
    let records: () -> Void
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var progress = 0.0
    @State private var opened = false

    var body: some View {
        ZStack {
            if opened {
                letter
                    .position(destination)
                    .transition(.scale(scale: 0.35).combined(with: .opacity))
            } else {
                envelope
                    .modifier(Delivery(progress: progress, start: origin, end: destination))
                    .allowsHitTesting(false)
            }
        }
        .task {
            if !reduced {
                withAnimation(.easeInOut(duration: 1.25)) { progress = 1 }
                do { try await Task.sleep(for: .milliseconds(1350)) } catch { return }
            }
            withAnimation(reduced ? nil : .easeOut(duration: 0.28)) { opened = true }
        }
    }

    private var envelope: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(Color.cream.gradient)
            Path { p in
                p.move(to: CGPoint(x:0,y:0))
                p.addLine(to: CGPoint(x:54,y:38))
                p.addLine(to: CGPoint(x:108,y:0))
            }.stroke(Color.ink.opacity(0.7), lineWidth: 1)
            Circle().fill(Color(red:0.49,green:0.09,blue:0.04).gradient)
                .frame(width:24,height:24)
                .overlay(Text("✦").foregroundStyle(Color.gold))
                .shadow(radius:2,y:1)
        }.frame(width:108,height:68).shadow(color:.black.opacity(0.6),radius:6,y:4)
    }

    private var letter: some View {
        VStack(spacing: 9) {
            HStack {
                Image(systemName: "envelope.open")
                Text("猫头鹰来信").tracking(3)
                Spacer()
                Button(action: dismiss) { Image(systemName: "xmark").padding(5) }
                    .accessibilityLabel("收起信件")
            }.font(.system(size:14,weight:.medium,design:.serif))
            Text(record.title).font(.custom("STKaiti",size:23)).lineLimit(1)
            Text("已专注 " + record.elapsed.durationText + " · 已记入手记")
                .font(.system(size:14,design:.serif))
            HStack(spacing:24) {
                if let complete { Button("完成待办", action: complete) }
                Button("查看手记", action: records)
                Button("收下", action: dismiss)
            }.font(.system(size:14,weight:.semibold,design:.serif)).padding(.top,6)
        }
        .buttonStyle(.plain).foregroundStyle(Color.ink)
        .frame(width: 314,height: 156)
        .background {
            Image(nsImage:paper).resizable().frame(width: 722,height:480)
                .offset(x:-0.75,y:-16.75).allowsHitTesting(false)
                .shadow(color:.black.opacity(0.55),radius:10,y:6)
        }
    }
}

private struct Delivery: AnimatableModifier {
    var progress: Double
    let start: CGPoint
    let end: CGPoint
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.scaleEffect(0.32 + 0.95*progress)
            .rotationEffect(.degrees(-16*(1-progress)+sin(progress*3 * .pi)*12))
            .position(x: start.x+(end.x-start.x)*progress+sin(progress * .pi)*86,
                      y: start.y+(end.y-start.y)*progress-sin(progress * .pi)*105)
    }
}
