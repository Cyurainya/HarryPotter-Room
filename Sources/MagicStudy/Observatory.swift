import SwiftUI

enum RoomPage { case manual, telescope }

struct RoomReader: View {
    let page: RoomPage
    let close: () -> Void
    let records: () -> Void
    @State private var index = 0
    @State private var lines = true
    private let charts: [(String,String,[CGPoint])] = [
        ("仙后座","五颗亮星在北天写下一个 W。", [(-32,-14),(-18,10),(-3,-3),(12,14),(31,-16)]),
        ("北斗七星","顺着斗柄，找到四颗星围成的斗身。", [(-36,-15),(-22,-13),(-13,-6),(0,-4),(5,13),(25,17),(34,-1),(0,-4)]),
        ("天鹅座","沿着银河展开双翼，寻找北十字。", [(-23,25),(4,-4),(18,-22),(4,-4),(-16,-19),(4,-4),(23,12)])
    ].map { ($0.0,$0.1,$0.2.map { CGPoint(x:$0.0,y:$0.1) }) }

    var body: some View {
        GeometryReader { geo in
            let bookScale = min(1.14,geo.size.width/1040,geo.size.height/710)
            let scale = min(1.15,geo.size.width/860,geo.size.height/560)
            ZStack {
                Color.black.opacity(0.71).onTapGesture(perform: close)
                Group {
                    if page == .manual { grimoire(size:geo.size, scale:bookScale) } else { telescope }
                }
                .overlay(alignment:.topTrailing) {
                    Button(action:close) { Image(systemName:"xmark.circle").font(.title2) }
                        .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("关闭")
                        .foregroundStyle(Color.gold).padding(18)
                }
                .scaleEffect(page == .manual ? bookScale : scale)
            }.frame(width:geo.size.width,height:geo.size.height)
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var opened = Date()
    @State private var settled = false
    private static func texture(_ name:String) -> Image {
        let url = RoomAssets.bundle.url(forResource:name,withExtension:"png",subdirectory:"Resources")!
        return Image(nsImage:NSImage(contentsOf:url)!)
    }
    private static let spread = texture("grimoire")
    private static let cover = texture("grimoire-cover")

    private func ease(_ value:Double) -> Double {
        let x = min(1,max(0,value))
        return x*x*(3-2*x)
    }

    private func grimoire(size:CGSize, scale:CGFloat) -> some View {
        TimelineView(.animation(paused: reduced || settled)) { clock in
            let t = reduced || settled ? 2 : clock.date.timeIntervalSince(opened)
            let lift = ease(t/0.52)
            let turn = ease((t-0.38)/0.82)
            let zoom = 0.2 + 0.8*lift
            let roomWidth = max(size.width,size.height*2528/1680)
            ZStack {
                sheet(left:false)
                    .brightness(-0.32*(1-turn))
                    .offset(x:240)
                if turn < 0.5 {
                    Self.cover.resizable().frame(width:480,height:640)
                        .rotation3DEffect(.degrees(-180*turn),axis:(0,1,0),anchor:.leading,perspective:0.32)
                        .offset(x:240)
                } else {
                    sheet(left:true)
                        .brightness(-0.27*sin(.pi*turn))
                        .rotation3DEffect(.degrees(180*(1-turn)),axis:(0,1,0),anchor:.trailing,perspective:0.32)
                        .offset(x:-240)
                }
                if t > 0.85 && t < 1.45 {
                    Circle().fill(.mint).blur(radius:26).frame(width:124,height:124)
                        .blendMode(.screen).opacity(0.7*sin(.pi*(t-0.85)/0.6))
                        .offset(x:220,y:175).allowsHitTesting(false)
                }
            }
            .frame(width:960,height:640)
            .foregroundStyle(Color(red:0.20,green:0.085,blue:0.035))
            .shadow(color:.black.opacity(0.68),radius:18,y:12)
            .scaleEffect(zoom)
            .offset(x:roomWidth*0.13*(1-lift)/scale-240*zoom*(1-turn),
                    y:roomWidth*0.161*(1-lift)/scale)
            .allowsHitTesting(turn == 1)
        }
        .task {
            try? await Task.sleep(for:.seconds(1.46))
            settled = true
        }
    }

    private func sheet(left:Bool) -> some View {
        Self.spread.resizable().frame(width:960,height:640)
            .frame(width:480,alignment:left ? .leading : .trailing).clipped()
            .overlay(alignment:.top) {
                VStack(alignment:.leading,spacing:14) {
                    Text(left ? "Ⅰ  ·  魔法手册" : "Ⅱ  ·  书房奇物")
                        .font(.system(size:28,weight:.bold,design:.serif)).tracking(4)
                        .frame(maxWidth:.infinity)
                    Rectangle().frame(height:1).opacity(0.45)
                    if left {
                        Text("开启魔杖，在书房空白处按住 ⌥ 和鼠标左键，一笔画出符号，松开鼠标施法。").lineSpacing(4)
                        ForEach(["○   明灭咒    切换烛光","△   换景咒    变换窗外天气","☆   星落咒    召唤流星雨","ϟ   雷霆咒    向左下、向右、再向左下","∞   悬浮咒    横画八字，让书本浮起"], id: \.self) { Text($0) }
                    } else {
                        Text("黄铜望远镜").bold()
                        Text("点击书架下层的镜筒切换星图。藏起连线，试着自己认出星座。")
                        Text("书架与壁炉").bold()
                        Text("拖入书架收好文件，点书打开。拖进壁炉并确认后，文件会移到废纸篓。")
                        Text("沙漏与来信").bold()
                        Text("点沙漏专注 25 分钟，右键可改时长。计时结束，猫头鹰会送来信件。")
                        Button("翻阅专注手记  →", action:records).buttonStyle(.plain).underline()
                    }
                }
                .font(.system(size:17,design:.serif))
                .frame(width:346,alignment:.leading)
                .offset(x:left ? 20 : -20,y:65)
            }
    }

    private var telescope: some View {
        let chart = charts[index]
        return HStack(spacing:38) {
            Canvas { ctx, size in
                for i in 1...680 {
                    let x = sin(Double(i)*12.9898)*43758.54
                    let y = sin(Double(i)*78.233)*26381.39
                    let r = i.isMultiple(of:19) ? 2.2 : 1.1
                    ctx.fill(Path(ellipseIn:CGRect(x:(x-floor(x))*420,y:(y-floor(y))*420,width:r,height:r)),with:.color(.white.opacity(0.25+Double(i%6)/10)))
                }
                let stars = chart.2.map { CGPoint(x:210+$0.x*4.6,y:210+$0.y*4.6) }
                if lines {
                    var path = Path()
                    path.addLines(stars)
                    ctx.stroke(path,with:.color(.gold.opacity(0.8)),lineWidth:1)
                }
                for p in stars {
                    let halo = Path(ellipseIn:CGRect(x:p.x-18,y:p.y-18,width:36,height:36))
                    ctx.fill(halo,with:.radialGradient(Gradient(colors:[.white,.cyan.opacity(0)]),center:p,startRadius:1,endRadius:17))
                    ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(.white))
                }
            }
            .frame(width:420,height:420)
            .background(RadialGradient(colors:[Color(red:0.09,green:0.2,blue:0.38),.black],center:.center,startRadius:10,endRadius:228))
            .clipShape(Circle()).overlay(Circle().stroke(Color.gold,lineWidth:2))
            .overlay(Circle().stroke(Color.gold.opacity(0.5)).padding(-7))
            VStack(alignment:.leading,spacing:24) {
                Text("观星镜   /   0\(index+1)").tracking(3).foregroundStyle(Color.gold)
                Text(chart.0).font(.system(size:31,design:.serif))
                Text(chart.1).lineSpacing(6).frame(height:64,alignment:.top)
                Toggle("星座连线",isOn:$lines).toggleStyle(.switch).tint(.brown)
                HStack {
                    Button("‹  上一幅") { index = (index+charts.count-1)%charts.count }
                    Button("下一幅  ›") { index = (index+1)%charts.count }
                }
            }.frame(width:200)
        }.padding(40).background(Color(red:0.035,green:0.055,blue:0.1),in:RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.gold.opacity(0.6)))
    }
}

struct ThunderLight: View {
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var fade = false
    var body: some View {
        ZStack {
            if !reduced {
                RadialGradient(colors:[.cyan.opacity(0.55),.blue.opacity(0.12),.clear],center:UnitPoint(x:0.61,y:0.33),startRadius:20,endRadius:780)
            }
            Canvas { ctx, size in
                ctx.clip(to:WindowPanes().path(in:CGRect(origin:.zero,size:size)))
                var bolt = Path()
                bolt.addLines([CGPoint(x:323,y:195),CGPoint(x:256,y:345),CGPoint(x:299,y:330),CGPoint(x:233,y:457),CGPoint(x:266,y:444),CGPoint(x:164,y:650)])
                bolt.move(to:CGPoint(x:272,y:382))
                bolt.addLines([CGPoint(x:365,y:446),CGPoint(x:356,y:466),CGPoint(x:441,y:567)])
                ctx.addFilter(.shadow(color:.cyan,radius:18))
                ctx.stroke(bolt,with:.color(.white),lineWidth:5)
            }.frame(width:566,height:900).scaleEffect(0.5).position(x:776.5,y:225)
        }.frame(width:1264,height:840).blendMode(.screen)
        .opacity(fade ? 0 : 1)
        .onAppear { withAnimation(.easeOut(duration:1.4)) { fade = true } }
    }
}

struct Levitation: ViewModifier {
    let active: Bool
    let distance: CGFloat
    @Environment(\.accessibilityReduceMotion) var reduced
    func body(content:Content) -> some View {
        content.shadow(color:.yellow.opacity(active ? 0.6 : 0),radius:7)
            .rotationEffect(.degrees(active && !reduced ? -6 : 0))
            .offset(y:active && !reduced ? -distance : 0)
            .animation(.easeInOut(duration:0.85),value:active)
    }
}
