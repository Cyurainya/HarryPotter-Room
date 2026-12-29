import Foundation

enum WandSpell: Equatable {
    case circle, star, triangle, lightning, infinity

    // Compare uniformly spaced samples independent of speed, rotation and starting point.
    static func recognize(_ points: [CGPoint]) -> WandSpell? {
        guard points.count >= 4, let first = points.first, let last = points.last else { return nil }
        let xs = points.map(\.x), ys = points.map(\.y)
        let width = xs.max()! - xs.min()!, height = ys.max()! - ys.min()!
        let span = max(width,height)
        guard min(width,height) >= 36 else { return nil }
        if abs(first.y-last.y) > height*0.78, height >= 60, width < height*1.35 {
            // A long middle bar shifts both corners away from the narrow template.
            // Check the three strokes directly, independent of sampling speed.
            if wideBolt(points, width: width, height: height) { return .lightning }
            // Open bolt: two descending diagonals separated by a backwards stroke.
            let path = normalized(points, closed: false)
            for sign: CGFloat in [-1,1] {
                let bolt = normalized([CGPoint(x:32,y:0), CGPoint(x:0,y:55*sign),
                                       CGPoint(x:48,y:45*sign), CGPoint(x:12,y:100*sign)], closed:false)
                let score = zip(path,bolt).reduce(CGFloat.zero) { sum, pair in
                    sum + pair.0.x*pair.1.x + pair.0.y*pair.1.y
                }
                if abs(score) > 0.948 { return .lightning }
            }
            return nil
        }
        guard min(width,height) >= span*0.28,
              hypot(first.x-last.x,first.y-last.y) < span*0.42 else { return nil }
        let samples = normalized(points)
        let candidates: [(WandSpell,[CGPoint])] = [(.infinity, loops),(.triangle, delta),(.circle, ring),(.star,pentagram),(.star,outline)]
        var best: CGFloat = 0.944
        var result: WandSpell?
        for (spell, pattern) in candidates {
            if spell != .infinity && min(width,height) < span*0.52 { continue }
            for direction in [-1,1] {
                for shift in 0..<count {
                    var dot: CGFloat = 0, cross: CGFloat = 0
                    for i in 0..<count {
                        let a = samples[i], b = pattern[(shift+count+i*direction)%count]
                        dot += a.x*b.x + a.y*b.y
                        cross += a.x*b.y - a.y*b.x
                    }
                    let score = hypot(dot,cross)
                    if score > best { best = score; result = spell }
                }
            }
        }
        return result
    }

    private static func wideBolt(_ points: [CGPoint], width: CGFloat, height: CGFloat) -> Bool {
        guard width >= height * 0.55,
              let left = points.indices.min(by: { points[$0].x < points[$1].x }),
              let right = points.indices.max(by: { points[$0].x < points[$1].x }) else { return false }
        let a = points[0], b = points[min(left,right)]
        let c = points[max(left,right)], d = points[points.count-1]
        let direction: CGFloat = b.x < c.x ? 1 : -1
        guard (a.x-b.x)*direction > width*0.16, (c.x-d.x)*direction > width*0.16,
              abs(b.y-c.y) < height*0.24, abs(a.y-b.y) > height*0.22,
              abs(c.y-d.y) > height*0.22 else { return false }
        let length = zip(points,points.dropFirst()).reduce(CGFloat.zero) { total, pair in
            total + hypot(pair.0.x-pair.1.x, pair.0.y-pair.1.y)
        }
        let direct = hypot(a.x-b.x,a.y-b.y) + hypot(b.x-c.x,b.y-c.y) + hypot(c.x-d.x,c.y-d.y)
        return length < direct*1.20
    }

    private static let count = 60
    private static let loops = normalized((0..<120).map { i -> CGPoint in
        let t = Double(i) * .pi / 60
        return CGPoint(x: sin(t), y: 0.46*sin(2*t))
    })
    private static let delta = pattern(3, step: 1)
    private static let ring = pattern(60, step: 1)
    private static let pentagram = pattern(5, step: 2)
    private static let outline = pattern(10, step: 1)
    private static func pattern(_ n: Int, step: Int) -> [CGPoint] {
        normalized((0..<n).map { i in
            let angle = CGFloat(i*step)*2 * .pi / CGFloat(n)
            let r: CGFloat = n == 10 && !i.isMultiple(of: 2) ? 0.43 : 1
            return CGPoint(x: cos(angle)*r, y: sin(angle)*r)
        })
    }

    private static func normalized(_ points: [CGPoint], closed: Bool = true) -> [CGPoint] {
        let path = closed ? points + [points[0]] : points
        var lengths: [CGFloat] = [0]
        for (a,b) in zip(path,path.dropFirst()) {
            lengths.append(lengths.last! + hypot(b.x-a.x,b.y-a.y))
        }
        var index = 1
        var sampled: [CGPoint] = []
        for i in 0..<count {
            let distance = lengths.last! * CGFloat(i) / CGFloat(closed ? count : count-1)
            while index < lengths.count-1 && lengths[index] < distance { index += 1 }
            let a = path[index-1], b = path[index]
            let t = (distance-lengths[index-1])/max(0.000001,lengths[index]-lengths[index-1])
            sampled.append(CGPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t))
        }
        let x = sampled.map(\.x).reduce(0,+)/CGFloat(count)
        let y = sampled.map(\.y).reduce(0,+)/CGFloat(count)
        var energy: CGFloat = 0
        for p in sampled { energy += (p.x-x)*(p.x-x) + (p.y-y)*(p.y-y) }
        let scale = sqrt(energy)
        return sampled.map { CGPoint(x:($0.x-x)/scale,y:($0.y-y)/scale) }
    }
}
