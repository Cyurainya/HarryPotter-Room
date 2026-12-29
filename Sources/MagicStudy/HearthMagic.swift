import SwiftUI

struct HearthConfirmation: View {
    let files: [HearthFile]
    let paper: NSImage
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Label("将文件移入废纸篓？", systemImage: "flame.fill")
                .font(.custom("STKaiti",size:26))
            Text("共 \(files.count) 个文件 · 清空前可从废纸篓恢复")
                .font(.system(size:14,design:.serif))
            Divider()
            ScrollView {
                VStack(spacing: 9) {
                    ForEach(files) { item in
                        HStack {
                            Image(systemName: item.bookID == nil ? "doc" : "book.closed")
                            VStack(alignment:.leading) {
                                Text(item.name).font(.system(size:15, weight:.medium,design:.serif)).lineLimit(2)
                                Text(item.bookID == nil ? item.url.deletingLastPathComponent().path : "书架 · 同时解除待办关联")
                                    .font(.caption).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                        }.help(item.url.path)
                    }
                }
            }
            HStack(spacing: 45) {
                Button("取消", action: cancel).keyboardShortcut(.cancelAction)
                Button(action: confirm) {
                    Text("确认移入废纸篓").padding(.horizontal,16).padding(.vertical,8)
                        .foregroundStyle(Color.cream)
                        .background(Color(red:0.45,green:0.09,blue:0.04).gradient,in: Capsule())
                }
            }.buttonStyle(.plain)
        }
        .foregroundStyle(Color.ink).frame(width:418,height:262)
        .frame(width:540,height:356)
        .background {
            Image(nsImage:paper).resizable().frame(width:1014,height:674)
                .offset(x:-1,y:-23.5).allowsHitTesting(false)
        }
        .background(Color.clear.contentShape(Rectangle()).onTapGesture {})
    }
}

struct HearthMagic: View {
    let start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: reduced)) { clock in
            let t = start.map { min(1,max(0,clock.date.timeIntervalSince($0)/1.65)) } ?? 0
            let a = reduced ? 0 : clock.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(RadialGradient(colors:[.yellow.opacity(0.55),.orange.opacity(0.38),.clear],center:.center,startRadius:3,endRadius:125))
                ForEach([0,1],id: \.self) { n in
                    Circle().stroke(Color.cream,style:StrokeStyle(lineWidth:1.5,dash:n == 0 ? [2,8] : [35,4,3,4]))
                        .frame(width:n == 0 ? 151 : 138)
                        .rotationEffect(.degrees(a * (n == 0 ? 38 : -27)))
                }
                if start != nil && !reduced {
                    Canvas { ctx,_ in
                        let f = min(1,t*1.55)
                        let edge = 152 - 90*f
                        var paper = Path()
                        paper.move(to: CGPoint(x:92,y:62))
                        paper.addLine(to: CGPoint(x:158,y:62))
                        for x in stride(from:158,through:92,by:-2) {
                            paper.addLine(to:CGPoint(x:Double(x),y:max(62,edge+sin(Double(x)*0.4+t*24)*4)))
                        }
                        paper.closeSubpath()
                        if f < 1 {
                            ctx.fill(paper,with:.linearGradient(Gradient(colors:[.cream,.gold,.brown,.orange,.yellow]),startPoint:CGPoint(x:125,y:edge-34),endPoint:CGPoint(x:125,y:edge)))
                        }
                        for i in 0..<86 {
                            let delay = Double(i*31%89)/150
                            let age = (t-delay)*2.6
                            guard age >= 0 && age < 1 else { continue }
                            let x = 92+Double((i*17)%67)+sin(age*6+Double(i))*18
                            let y = 152-135*delay-115*age
                            let r = 3*(1-age)+0.4
                            ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:r,height:r*1.7)),with:.color(i%3 == 0 ? .orange : .cream))
                        }
                    }.rotationEffect(.degrees(-12))
                }
            }.frame(width:250,height:250)
            .opacity(reduced ? 0.6 : 1-t*t)
            .shadow(color:.orange,radius:5)
        }.allowsHitTesting(false)
    }
}
