import CoreGraphics
import Foundation

nonisolated extension TravelPainter {
    func camelMotif(_ z: Int) {
        shape(
            [
                [-25, 3], [-24, -13, -17, -16, -12, -5], [-5, -22, 3, -18, 7, -5],
                [18, 5, 14, -28, 25, -26], [35, -24], [36, -19], [28, -20], [25, -4, 26, 10, 12, 11],
                [-16, 9], [-24, 9, -25, 3],
            ], z)
        for a in [-18.0, -12, 6, 12] { line([[a, 5], [a - 1, 18], [a + 2, 25]], z, 2.9) }
        line([[-22, 2], [-28, 3, -28, 12, -32, 14]], z, 2)

    }

    func singingSands() {
        func tone(_ a: Int, _ b: Int) -> Int { night ? b : a }
        let gold = tone(0xffdd85, 0x92b8ce)
        let sunlit = tone(0xffad49, 0x5d8bad)
        let dune = tone(0xcd6025, 0x2e527c)
        let shade = tone(0x8b3426, 0x172e56)
        let near = tone(0x541f24, 0x0a1d38)
        let edge = tone(0xffcc72, 0x709db2)

        let count = min(4, 2 + Int(random(0, 3)))
        shape(
            [
                [0, 173], [141, 105, 223, 180, 313, 173], [386, 177, 435, 105, 545, 139], [545, 300],
                [0, 300],
            ], tone(0xf49642, 0x55789e))
        shape(
            [
                [0, 154], [173, 195, 215, 141, 279, 158], [400, 196, 411, 123, 545, 162], [545, 293],
                [0, 297],
            ], tone(0xe97c36, 0x355f8a))
        gradient(
            curve([
                [0, 121], [71, 119, 98, 154, 202, 179], [341, 220, 408, 133, 540, 111], [540, 280],
                [0, 280],
            ]), [gold, dune])
        shape([[0, 122], [100, 115, 166, 219, 348, 188], [209, 200, 119, 173, 0, 227]], dune, 0.88)
        shape([[540, 110], [433, 120, 410, 191, 311, 194], [462, 184, 509, 140, 540, 149]], dune)
        shape(
            [
                [0, 164], [82, 133, 210, 228, 335, 194], [480, 148, 505, 157, 540, 154], [540, 300],
                [0, 299],
            ], sunlit)
        shape([[0, 171], [135, 147, 232, 250, 437, 178], [301, 255, 104, 173, 0, 203]], dune, 0.84)
        shape(
            [[546, 143], [486, 151, 456, 204, 334, 215], [467, 210, 497, 177, 546, 193]], dune, 0.66)
        shape(
            [[218, 216], [291, 190, 420, 209, 504, 181], [453, 237, 329, 264, 218, 216]],
            tone(0x538981, 0x45849d))
        shape(
            [[254, 210], [356, 199, 420, 213, 493, 187], [444, 216, 351, 208, 254, 210]], gold, 0.75)
        for _ in 0..<40 {
            let x = random(280, 458)
            let y = random(208, 218)
            fill(oval(x, y, random(1, 17), 0.7), gold, 0.57)
        }
        for _ in 0..<48 {
            let x = random(265, 439)
            let y = 205 - (x - 330) * 0.025
            let h = random(4, 15)
            fill(oval(x, y - h / 2, h * 0.26, h * 0.66), shade)
        }
        func pagoda(_ x: Double, _ y: Double, _ w: Double, _ floors: Int) {
            transform(x, y, w) {
                for j in 0..<floors {
                    let a = Double(j)
                    let b = -10 * a
                    rect(-10 + a, b - 9, 20 - 2 * a, 9, shade)
                    for dx in [-5.0, 0, 5] { rect(dx - 1, b - 6, 2, 4, night ? 0xffc065 : 0xe79945) }
                    let l = 17 - a * 2
                    shape(
                        [
                            [-l, b - 11], [-l + 3, b - 7, -6, b - 12, 0, b - 18],
                            [6, b - 12, l - 3, b - 7, l, b - 11], [l - 4, b - 7], [-l + 4, b - 7],
                        ], shade)
                }
                line([[0, -Double(floors) * 10], [0, -Double(floors) * 10 - 11]], shade, 1.3)
            }
        }
        pagoda(351, 204, 1.08, 3)
        pagoda(323, 205, 0.75, 1)
        pagoda(381, 204, 0.89, 1)
        pagoda(300, 204, 0.68, 1)
        shape(
            [
                [0, 205], [111, 185, 268, 259, 441, 203], [473, 196, 512, 185, 541, 189], [541, 356],
                [0, 356],
            ], dune)
        func ridge(_ x: Double) -> Double { return 254 - 26 * cos((x - 115) / 100) }
        let ground =
            (0...135).map { [Double($0 * 4), ridge(Double($0 * 4))] } + [[540, 354], [0, 354]]
        gradient(curve(ground), [shade, near])
        line(Array(ground.dropLast(2)), edge, 1.8)
        do {
            var prev: CGPoint?
            for j in 0..<count {
                let x = 55 + Double(j) * 79
                let s = 1.03 + Double(j) * 0.06
                let y = ridge(x) + 1 - 24 * s
                if let a = prev {
                    line([[a.x, a.y], [(a.x + x) * 0.5 - 16, y + 7, x - 23 * s, y + 1]], near, 1.25)
                }
                transform(x, y, s, atan(0.26 * sin((x - 115) / 100)) * 57.2958) {
                    camelMotif(near)
                    shape([[-10, -4], [3, -6], [2, 3], [-10, 4]], tone(0xcc5832, 0xb3553d))
                    line([[-10, 1], [2, -1]], gold, 1.0)
                }
                prev = CGPoint(x: x + 30 * s, y: y - 19 * s)
            }
        }
        for j in 0..<11 {
            let z = Double(j)
            line(
                [[0, 247 + z * 6], [189, 198 + z * 12, 307, 334 + z * 2, 540, 302 + z * 3]], sunlit, 0.95,
                0.22)
        }
        gradient(
            curve([[0, 329], [205, 325, 419, 191, 542, 231], [542, 360], [0, 360]]),
            [sunlit, dune, shade])
        for j in 0..<12 {
            let k = Double(j) * 5
            line(
                [[231 + k * 1.8, 323 + k], [353, 293 + k, 483, 229 + k, 540, 238 + k]], gold, 0.89, 0.44)
        }
        shape([[0, 297], [141, 279, 266, 351, 540, 292], [540, 360], [0, 360]], near)
        for _ in 0..<38 {
            let x = random(0, 536)
            let y = random(329, 355)
            for _ in 0..<7 {
                let w = random(-11, 11)
                let h = random(3, 22)
                shape(
                    [[x, y], [x + 0.5 * w, y - h * 0.8, x + w, y - h], [x + 0.3 * w, y - h * 0.46, x, y]],
                    shade)
            }
        }

    }

    func yellowClothReflection() {
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: 540 / 960.0, y: 350 / 490.0)
        let pine = 0x123e3d
        let day = 0x285855
        let water: Double = 306
        gradient(box(0, water, 960, 490 - water), [0xffe4ac, 0xb9d2ae, 0x61a398, 0x256568])
        func range(_ mountains: [[Double]], _ tones: [Int], _ alpha: Double, _ reflection: Double) {
            var profile = [[Double]]()
            for m in mountains {
                let x = m[0]
                let y = m[1]
                let w = m[2]
                let h = water - y
                let off = random(-0.2, 0.2)
                let sx = x + w * off
                let sy = y + h * 0.045
                let left = x - w
                let right = x + w
                if profile.isEmpty { profile.append([left, water + 1]) }
                let slope = random(0.43, 0.74)
                profile.append([
                    left + w * 0.5, y + h * slope, sx - 0.42 * w, y + h * 0.13, sx - 0.25 * w, sy + 3,
                ])
                profile.append([sx - w * 0.09, y - 4, sx + w * 0.14, y - 3, sx + w * 0.25, sy])
                profile.append([sx + w * 0.56, sy + h * 0.12, right - w * 0.59, y + h * 0.65, right, water])
            }
            guard let end = mountains.last, let start = mountains.first else { return }
            let a = start[0] - start[2]
            let b = end[0] + end[2]
            profile.append([b, water + 3])
            profile.append([a, water + 3])
            profile.append([])
            let s = curve(profile)
            clip(box(0, 0, 960, water)) {
                gradient(s, tones, alpha)
                if reflection > 0.43 {
                    clip(s) {
                        for m in mountains {
                            let x = m[0]
                            let y = m[1]
                            let w = m[2]
                            let h = water - y
                            for _ in 0..<35 {
                                let curveX = x + random(-0.52, 0.55) * w
                                let curveY = y + random(-0.08, 0.76) * h
                                let stop = curveY + h * random(0.25, 0.83)
                                let endX = curveX + random(-0.3, 0.04) * w
                                shape(
                                    [
                                        [curveX, curveY],
                                        [curveX + random(-0.05, 0.09) * w, curveY + h * 0.2, endX, stop],
                                        [curveX - 4, curveY + h * 0.3, curveX, curveY],
                                    ], random() < 0.6 ? 0xffdc93 : 0x123d3e, random(0.02, 0.13))
                            }
                        }
                    }
                }
            }
            clip(box(0, water, 960, 190)) {
                transform(0, water * 1.74) {
                    context.scaleBy(x: 1, y: -0.74)
                    gradient(s, tones, reflection)
                }
            }
        }
        range(
            [
                [-20, 153, 157], [130, 175, 123], [281, 156, 101], [370, 121, 95], [430, 196, 60],
                [486, 230, 41], [563, 190, 52], [657, 89, 106], [759, 161, 91], [884, 130, 164],
            ], [0x83b4a6, 0xffe2ad], 0.64, 0.18)
        range(
            [
                [-40, 105, 114], [103, 139, 125], [199, 189, 88], [291, 167, 90], [383, 199, 81],
                [439, 231, 43], [468, 257, 36], [534, 235, 31], [622, 139, 98], [705, 86, 116],
                [855, 73, 154], [963, 117, 110],
            ], [0x5c998f, 0x91b7a0, 0xf9dfad], 0.78, 0.32)
        range(
            [
                [-44, 117, 80], [84, 151, 114], [137, 181, 99], [189, 215, 84], [255, 199, 84],
                [318, 225, 70], [383, 246, 59], [417, 264, 64],
            ], [0x387f7e, 0x89b09a, 0xc3c79d], 0.93, 0.5)
        range(
            [
                [567, 240, 67], [630, 179, 81], [696, 144, 83], [766, 64, 112], [834, 98, 116],
                [960, 125, 119],
            ], [0x327476, 0x62988c, 0x99b694], 0.97, 0.55)
        range(
            [[-12, 116, 99], [72, 199, 117], [152, 236, 77], [243, 261, 99]],
            [0x1e595b, 0x377c72, 0x73a189], 1, 0.75)
        range(
            [[718, 234, 80], [789, 190, 75], [894, 93, 120], [974, 63, 82]],
            [0x1b545b, 0x306f68, 0x69a189], 1, 0.68)
        for _ in 0..<44 {
            let x = random(8, 960)
            let y = random(225, 305)
            fill(oval(x, y, random(25, 140), random(0.6, 4)), 0xffe9bd, random(0.06, 0.29))
        }
        for i in 0..<2 {
            let edge: Double = i == 0 ? 302 : 319
            let width: Double = i == 0 ? 424 : 380
            transform(i == 0 ? 0 : 960, 0) {
                let slope: Double = i == 0 ? 1 : -1
                for j in 0..<260 {
                    let x = random(0, width)
                    let u = 1 - x / width
                    let h = random(10, 42) * u + 4
                    let y = edge - 3
                    let col = [0x35776a, 0x236659, 0x4a8466, 0x6f9467][j % 4]
                    fill(oval(slope * x, y - h * 0.45, h * random(0.21, 0.64), h * 0.67), col)
                    fill(oval(slope * x, edge + h * 0.28, h * 0.5, h * 0.63), col, 0.32)
                }
                for _ in 0..<43 {
                    let x = random(0, width)
                    let h = random(3, 28) * (1 - x / width)
                    fill(oval(x * slope, edge - h * 0.57, h * 0.57, h * 0.64), 0x225849)
                }
                shape(
                    [
                        [0, edge - 18], [slope * width * 0.56, edge - 9, slope * width, edge - 3],
                        [slope * (width + 26), edge], [slope * width * 0.38, edge + 3, 0, edge + 7],
                    ], day)
                line(
                    [[0, edge + 7], [slope * width * 0.5, edge + 2, slope * (width + 26), edge]], 0xffdc91, 2)
            }
        }
        func village(_ x: Double, _ y: Double, _ s: Double) {
            transform(x, y, s) {
                for i in 0..<7 {
                    let a = Double(i) * 25
                    let h = random(9, 24)
                    rect(a, -h, 25, h, 0xffe7b3)
                    rect(a + 17, -h, 8, h, 0xc98854)
                    shape([[a - 4, -h + 1], [a + 3, -h - 8], [a + 21, -h - 8], [a + 29, -h + 1]], pine)
                    rect(a + 4, -h + 3, 4, 5, day)
                    rect(a + 10, -h + 3, 4, 5, day)
                    rect(a, 7, 23, 8, 0xffe5a7, 0.41)
                }
            }
        }
        village(156, 299, 0.73)
        village(835, 310, 0.78)
        for _ in 0..<720 {
            let x = random(0, 960)
            let y = random(306, 491)
            let w = random(2, 48)
            let h = random(0.2, 1.35)
            fill(oval(x, y, w, h), random() < 0.52 ? 0xffedc6 : 0x276560, random(0.05, 0.29))
        }
        for _ in 0..<165 {
            let y = random(305, 492)
            let w = (y - 294) / 2 + 3
            let x = 496 + random(-w, w)
            fill(oval(x, y, random(1, 11), random(0.25, 1.17)), 0xffecad, random(0.31, 1))
        }
        for _ in 0..<21 { star(random(420, 560), random(336, 487), random(1.2, 4.3), 0xfff9d1) }
        bird(341, 92, 1.0, day, -13)
        bird(381, 75, 0.82, day, 8)
        bird(404, 94, 0.61, day, 20)
        bird(573, 147, 0.76, pine, -12)
        bird(599, 138, 0.55, pine, 6)
        let dark = 0x123e3d
        let deep = 0x113837
        func raft() {
            shape(
                [
                    [-114, -13], [-88, -1, 61, -7, 107, -10], [98, 0, 71, 2, 47, 2], [-88, 3],
                    [-100, 2, -114, -13],
                ], deep)
            line([[-114, -12], [-90, -1, 62, -7, 107, -9]], 0xf3b14c, 2)
            for i in 0..<10 {
                let x = Double(i) * 16 - 79
                line([[x, -5], [x + 4, 0]], 0xb57c37, 1.3)
            }
            shape(
                [[-20, -6], [-14, -20, -15, -33, -4, -33], [25, -34], [36, -33, 38, -17, 37, -7]], 0xc98940)
            shape([[28, -6], [30, -33, 51, -38, 54, -7]], dark)
            for i in 0..<6 {
                let x = Double(i) * 8 - 13
                line([[x - 5, -6], [x - 3, -28, x + 7, -33]], 0x543f2b, 1.4)
            }
            line([[-54, -29], [-63, -6]], deep, 6)
            line([[-52, -29], [-41, -6]], deep, 6)
            shape(
                [[-61, -26], [-58, -56, -47, -57], [-42, -57, -42, -41, -44, -30], [-44, -26]], deep)
            fill(oval(-48, -58, 6, 7), deep)
            shape([[-65, -59], [-48, -69], [-31, -59]], 0xd3842f)
            line([[-65, -59], [-31, -59]], deep, 2)
            line([[-48, -51], [-38, -43], [-30, -49]], deep, 4)
            line([[-53, -48], [-58, -39], [-51, -32]], deep, 3.4)
            line([[-15, -69], [-99, 21]], deep, 2.2)
            rect(60, -41, 2, 34, dark)
            line([[60, -41], [81, -41], [81, -35]], dark, 1.8)
            fill(oval(81, -30, 4.7, 6.5), 0xd9572f)
            fill(oval(81, -30, 1.8, 6), 0xffb943)
            line([[81, -24], [81, -19]], 0xbf4c29, 1.5)
            fill(oval(-84, -14, 6, 4), deep)
            line([[-86, -13], [-88, -27, -93, -21], [-96, -21]], deep, 2.8)
            line([[-82, -14], [-76, -11]], deep, 2.8)
            line([[-85, -13], [-85, -7]], deep, 2.7)
        }
        transform(622, 405, 1.08) {
            for j in 0..<6 {
                stroke(
                    oval(-2, 4 + Double(j) * 2, 116 + Double(j) * 9, 3 + Double(j) * 2.4), 0xffde96, 1.3,
                    0.83 - Double(j) * 0.11)
            }
            transform(0, 6) {
                context.scaleBy(x: 1, y: -0.53)
                context.setAlpha(0.35)
                raft()
            }
            for _ in 0..<38 {
                let x = random(-87, 93)
                let y = random(5, 42)
                fill(oval(x, y, random(2, 13), 0.8), 0xc0cba4, 0.69)
            }
            raft()
        }
        func leaf(_ x: Double, _ y: Double, _ a: Double, _ w: Double, _ col: Int) {
            transform(x, y, w, a) {
                shape([[0, 0], [9, -3, 26, 1, 43, 17], [23, 9, 13, 13, 0, 0]], col)
            }
        }
        for k in 0..<8 {
            transform(-4, 495 - Double(k) * 19, 1.3 - Double(k) * 0.05, Double(k) * 3 - 43) {
                let col = k % 2 == 0 ? 0x124642 : 0x1d594e
                let h = random(64, 199)
                line([[-23, 0], [h * 0.6, -16, h, 8]], col, 2.1)
                for j in 0..<7 {
                    let u = Double(j) / 7
                    let y = -32 * u * (1 - u) + 8 * u * u
                    leaf(u * h, y, random(5, 42), random(0.77, 1.49), col)
                    leaf(u * h, y, random(-72, -31), random(0.54, 1.2), col)
                }
                leaf(h, 8, 1, 1.03, col)
            }
        }

        if night {
            rect(0, 0, 960, 490, 0x0b2950, 0.48)
        } else if sunset {
            rect(0, 0, 960, 490, 0xe05b28, 0.16)
        }
    }
    func clip(_ path: CGPath, _ draw: () -> Void) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        draw()
        context.restoreGState()
    }
    func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGPath {
        CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }
}
