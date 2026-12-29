import SwiftUI

// Coordinates match RoomObjects' 1264 × 840 stage.
struct StudyLight: View {
    let reduced: Bool
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval:1/20,paused:reduced || phase == .background)) { clock in
                Canvas { ctx, _ in
                    let t = reduced ? 0 : clock.date.timeIntervalSinceReferenceDate
                    for i in 1...38 {
                        let n = Double(i)
                        let u = n*0.618034+t*(0.004+0.001*Double(i%4))
                        let height = u-floor(u)
                        let alpha = sin(height * .pi)*(0.42+0.29*sin(n*7+t*1.4))
                        let x = 163+Double(i*347%919)+12*sin(t*0.42+n)
                        let y = 690-height*555
                        let r = i%4 == 0 ? 1.55 : 0.94
                        let p = CGPoint(x:x,y:y)
                        let halo = Path(ellipseIn:CGRect(x:x-7,y:y-7,width:14,height:14))
                        ctx.fill(halo,with:.radialGradient(Gradient(colors:[.orange.opacity(alpha*0.75),.clear]),center:p,startRadius:0,endRadius:7))
                        ctx.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)),with:.color(.cream.opacity(alpha)))
                    }
                }
            }
        }.frame(width:1264,height:840).blendMode(.screen).allowsHitTesting(false)
    }
}

// Load the unfiltered PNG once. The helmet cutout shares the exact same
// pixels as the room so its animated edge stays invisible at rest.
struct RoomBackdrop: View {
    static let illustration: NSImage = {
        let url = RoomAssets.bundle.url(forResource:"room-final",withExtension:"png",subdirectory:"Resources")!
        return NSImage(contentsOf:url)!
    }()

    let image: NSImage
    var body: some View {
        Image(nsImage:image).resizable().interpolation(.high)
    }
}
