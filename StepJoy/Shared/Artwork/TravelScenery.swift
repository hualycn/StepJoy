import CoreGraphics
import Foundation

nonisolated extension TravelPainter {
    var ink: Int { night ? 0x0e2540 : (sunset ? 0x502d40 : 0x154c4a) }
    var leaf: Int { night ? 0x28516a : (sunset ? 0x995142 : 0x3e826e) }
    var sand: Int { night ? 0x79a3b3 : (sunset ? 0xffbb66 : 0xffdf91) }
    var stone: Int { night ? 0x445e85 : (sunset ? 0xb96962 : 0x5d9298) }

    func landscape() {
        sky()
        // 地形与光照分开取随机数。同一地点换时段时山脊与房屋仍在原处。
        seed = seedForTerrain
        if place.motif == "骆驼" {
            singingSands()
            return
        }
        if place.name == "黄布倒影" {
            yellowClothReflection()
            return
        }
        if place.theme != .coast && place.theme != .city {
            ridge(177, height: 53, color: stone)
        }
        switch place.theme {
        case .alpine, .forest, .meadow: hills()
        case .desert: dunes()
        case .city: skyline()
        case .ancient: oldTown()
        case .lake, .coast, .river, .village: waterfront()
        }
    }

    private var seedForTerrain: UInt64 {
        place.id.utf8.reduce(17) { $0 &* 131 &+ UInt64($1) }
    }

    func sky() {
        let colors: [Int]
        switch light {
        case .morning: colors = [0x65acc3, 0xffedbc, 0xffbf81]
        case .daytime: colors = [0x408bc0, 0xb6e0e4, 0xfff5ce]
        case .sunset: colors = [0xb36180, 0xff9566, 0xffd579]
        case .night: colors = [0x0b1b40, 0x264f83, 0x6fa1b2]
        }
        gradient(box(0, 0, 540, 350), colors)
        if night {
            for _ in 0..<110 {
                fill(oval(random(0, 540), random(0, 164), random(0.4, 1.15)), paper, random(0.3, 1))
            }
            for _ in 0..<12 { star(random(0, 540), random(0, 121), random(1.4, 4), paper) }
            glow(395, 56, 86, 0xc6e4fd, 0.45)
            shape(
                [
                    [404, 31], [371, 25, 356, 67, 384, 82], [407, 94, 429, 73, 426, 59],
                    [403, 80, 376, 46, 404, 31],
                ], paper)
        } else {
            let x: Double = place.name == "黄布倒影" ? 277 : (light == .morning ? 124 : 392)
            let y: Double = sunset ? 114 : (light == .morning ? 94 : 64)
            glow(x, y, 127, 0xffce76, 0.75)
            fill(oval(x, y, sunset ? 48 : 32), 0xfff8d9)
            for i in 0..<4 {
                bird(158 + Double(i) * 27, 55 + random(-9, 7), random(0.45, 0.8), ink, random(-16, 18))
            }
        }
        for _ in 0..<17 {
            let x = random(-25, 550)
            let y = random(41, 167)
            fill(oval(x, y, random(16, 83), random(0.4, 2.4)), paper, night ? 0.08 : 0.35)
        }
    }

    private func ridge(_ base: Double, height: Double, color: Int) {
        var points = [[0.0, 350.0]]
        for i in 0...12 {
            points.append([Double(i) * 45, base - random(0, height)])
        }
        points.append([540, 350])
        shape(points, color)
    }

    private func pine(_ x: Double, _ y: Double, _ h: Double, _ color: Int) {
        rect(x - h * 0.015, y - h, h * 0.03, h, color)
        for j in 0..<5 {
            let tip = y - h + Double(j) * h * 0.135
            let radius = h * (0.078 + Double(j) * 0.028)
            shape(
                [
                    [x, tip], [x - radius, tip + h * 0.31], [x, tip + h * 0.28],
                    [x + radius, tip + h * 0.31],
                ], color)
        }
    }

    private func hills() {
        let snow = place.theme == .alpine || place.features.contains("雪峰")
        if snow {
            transform(random(-20, 22), 0) {
                shape(
                    [
                        [-35, 214], [97, 129], [136, 144], [197, 91], [211, 103], [262, 34], [321, 111],
                        [336, 96], [441, 177], [575, 212], [575, 285], [-35, 285],
                    ], ink)
                shape([[98, 171], [197, 91], [211, 103], [262, 34], [238, 129], [173, 177]], stone)
                shape(
                    [
                        [134, 151], [197, 91], [211, 103], [262, 34], [244, 92], [226, 100], [209, 128],
                        [197, 113], [174, 140],
                    ], sunset ? 0xffcb76 : paper)
                shape(
                    [
                        [262, 34], [321, 111], [299, 97], [305, 120], [269, 82], [275, 109], [235, 163],
                        [249, 111], [244, 92],
                    ], night ? 0x7aaac7 : 0xb2d7d9)
                shape([[262, 34], [321, 111], [272, 67]], sand)
                shape([[315, 133], [336, 96], [408, 154], [337, 119], [342, 139]], sand)
            }
        }
        shape([[0, 133], [173, 179, 222, 249, 540, 139], [540, 351], [0, 351]], leaf)
        for _ in 0..<105 {
            let x = random(0, 540)
            pine(x, 213 - abs(x - 267) * 0.19, random(7, 35), ink)
        }
        let field = night ? 0x325971 : (sunset ? 0xd67637 : 0xa1b957)
        gradient(
            curve([[0, 169], [169, 218, 275, 243, 540, 177], [540, 351], [0, 351]]), [field, sand, field])
        for _ in 0..<220 {
            fill(oval(random(0, 540), random(230, 350), random(0.5, 2.4), 0.8), paper, 0.62)
        }
        shape(
            [
                [157, 350], [93, 291, 416, 287, 270, 253], [174, 229, 307, 220, 305, 212],
                [309, 228, 219, 227, 283, 246], [469, 280, 191, 296, 242, 350],
            ], night ? 0x6aa1ae : paper)
        if place.theme == .meadow || place.motif == "牦牛" {
            for i in 0..<5 {
                transform(330 + Double(i) * 35, random(229, 275), random(0.64, 1)) {
                    fill(oval(0, 0, 15, 9), ink)
                    fill(oval(-13, 3, 6), ink)
                    for x in [-9.0, 9] { line([[x, 0], [x, 15]], ink, 3) }
                    line([[-18, 2], [-23, -1, -21, -6]], ink, 2)
                }
            }
        } else if place.motif == "布达拉宫" {
            for j in 0...3 { house(71 + Double(j) * 52, 246, scale: 1.2) }
            for j in 0...2 { house(99 + Double(j) * 52, 211, scale: 1.2) }
            rect(121, 135, 74, 48, 0xa13d28)
            rect(117, 130, 82, 7, sand)
        } else if place.motif.contains("寺") || place.motif.contains("亭") || place.motif == "关楼" {
            pavilion(160, 246, levels: 2)
        } else if place.theme == .alpine || place.motif.contains("屋") || place.motif == "马头墙" {
            house(149, 255, scale: 1.34)
            house(391, 223, scale: 0.65)
        }
        let foliage = place.theme == .forest
        for i in 0..<44 {
            let x = i % 2 == 0 ? random(-5, foliage ? 130 : 95) : random(427, 545)
            let y = random(246, 340)
            pine(x, y, random(25, 116), y > 280 ? ink : leaf)
        }
        shape([[0, 258], [125, 315, 132, 341, 146, 351], [0, 351]], ink)
        shape([[540, 263], [432, 305, 402, 318, 360, 351], [540, 351]], ink)
        if place.motif.contains("桃") || place.motif.contains("花") {
            for _ in 0..<100 {
                fill(oval(random(0, 130), random(252, 350), random(1, 5)), 0xffbbae, 0.82)
            }
        }
    }

    func house(_ x: Double, _ y: Double, scale: Double) {
        transform(x, y, scale) {
            rect(-25, -29, 50, 29, night ? stone : paper)
            rect(6, -29, 19, 29, sand)
            rect(-28, -34, 56, 7, 0xa1452c)
            rect(-30, -36, 60, 4, ink)
            for a in [-21.0, -10, 1, 12] { rect(a, -22, 6, 7, night ? 0xffcf74 : ink) }
            rect(-10, -10, 8, 10, ink)
        }
    }

    func pavilion(_ x: Double, _ y: Double, levels: Int) {
        transform(x, y) {
            for i in 0..<levels {
                let w = 38.0 - Double(i) * 4
                let h = Double(-i * 22)
                rect(-w * 0.59, h - 23, 1.18 * w, 24, sunset ? 0x944131 : ink)
                for j in -2...2 { rect(Double(j) * w / 5 - 1.5, h - 17, 3, 10, sand) }
                shape(
                    [
                        [-w, h - 24], [-w * 0.5, h - 22, -5, h - 35, 0, h - 38],
                        [6, h - 35, w * 0.5, h - 22, w, h - 24], [w - 5, h - 19], [-w + 5, h - 19],
                    ], ink)
                line([[-w, h - 24], [0, h - 32, w, h - 24]], sand, 1)
            }
        }
    }

    private func oldTown() {
        ridge(205, height: 48, color: leaf)
        let red = night ? 0x55384d : 0xba5135
        rect(0, 207, 540, 69, red)
        rect(0, 201, 540, 7, ink)
        for i in 0..<30 { rect(Double(i) * 18, 193, 10, 10, ink) }
        for x in [96.0, 270, 444] {
            let center = x == 270
            transform(x, 198, center ? 1.75 : 1.06) { pavilion(0, 0, levels: center ? 2 : 1) }
            fill(oval(x, 248, 18), ink)
            rect(x - 18, 248, 36, 32, ink)
        }
        gradient(box(0, 271, 540, 80), [sand, red])
        for i in -5...5 {
            let d = Double(i)
            line([[270 + 33 * d, 272], [270 + 81 * d, 350]], ink, 0.75, 0.45)
        }
        for h in [279.0, 294, 317, 347] { line([[0, h], [540, h]], ink, 0.75, 0.5) }
        if place.motif == "午门" {
            for x in [94.0, 446] {
                rect(x - 40, 202, 80, 85, red)
                transform(x, 203, 1.36) { pavilion(0, 0, levels: 2) }
            }
        }
    }

    private func skyline() {
        for layer in 0...2 {
            let base = 249.0
            for i in 0..<20 {
                let x = Double(i) * 29 - 9
                let height = random(28, 156) - Double(layer) * 10
                let tone = [stone, leaf, ink][layer]
                rect(x, base - height, 27, height, tone)
                for column in 0..<3 {
                    for row in 0..<Int(height / 12) where random() > 0.42 {
                        rect(
                            x + Double(column) * 8 + 3, base - height + Double(row) * 12 + 4, 5, 3, sand,
                            night ? 0.95 : 0.39)
                    }
                }
            }
        }
        if place.motif == "中国尊" {
            shape([[178, 246], [205, 146, 185, 44], [226, 44], [208, 146, 236, 246]], ink)
            for i in 0..<4 {
                let x = 194 + Double(i) * 7
                line([[x, 47], [205, 137, x, 240]], sand, 1, 0.6)
            }
        }
        gradient(box(0, 248, 540, 102), [leaf, ink])
        for i in 0...3 {
            let y = Double(i) * 22
            line(
                [[0, 257 + y], [249, 303 + y, 354, 203 + y, 540, 254 + y]], i % 2 == 0 ? sand : paper, 2.3,
                0.87)
        }
    }

    private func dunes() {
        for i in 0..<6 {
            let y = Double(i) * 31 + 152
            let a = random(-70, 70)
            let colors = [0xffcf71, 0xc95733, 0xf39144, 0x9d4840, 0xffb550, 0x8b4532]
            let tone = night ? (i % 2 == 0 ? leaf : ink) : colors[i]
            shape([[0, y], [149, y + a, 320, y - 76, 540, y - 27], [540, 351], [0, 351]], tone)
            line([[0, y], [149, y + a, 320, y - 76, 540, y - 27]], sand, 1.4)
        }
        if place.motif == "关楼" || place.motif == "九层楼" {
            rect(90, 224, 368, 32, ink)
            transform(275, 224, 1.32) { pavilion(0, 0, levels: place.motif == "关楼" ? 3 : 6) }
        } else if place.motif == "夯土城墙" || place.motif == "崖窟" {
            transform(263, 211, 3.4) { desertRelic(ink, sand) }
        }
    }

    // 风景与章面共用轮廓。用负空间保留洞窟与夯土墙的细节。
    func desertRelic(_ color: Int, _ detail: Int) {
        if place.motif == "夯土城墙" {
            shape(
                [
                    [-62, 13], [-59, -14], [-49, -12], [-46, -29], [-36, -32], [-31, -28], [-25, -39],
                    [-16, -37], [-10, -15], [0, -9], [13, -13], [20, -8], [30, -11], [34, -26], [46, -29],
                    [51, -23], [59, 13],
                ], color)
            shape([[-38, 13], [-36, -26], [-32, -19], [-28, 13]], detail, 0.55)
            for x in [-4.0, 15, 33] { line([[x, -3], [x + 4, -3]], detail, 3) }
            fill(oval(13, -33, 12), color)
        } else {
            shape(
                [
                    [-61, 13], [-55, -21], [-41, -29], [-33, -43], [-23, -47], [-4, -32], [7, -34],
                    [20, -23], [32, -28], [47, -18], [56, -16], [61, 13],
                ], color)
            for i in -3...3 {
                let x = Double(i) * 14
                let y = i == -1 ? -17.0 : -8.0
                shape([[x - 4, 6], [x - 4, y], [x, y - 9, x + 4, y], [x + 4, 6]], detail)
                line([[x - 6, 7], [x + 6, 7]], detail, 1.5)
            }
            bird(28, -39, 1, color, 12)
        }
    }
}
