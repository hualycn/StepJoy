import CoreGraphics
import Foundation

nonisolated extension TravelPainter {
    func waterfront() {
        let sea = place.theme == .coast
        let river = place.theme == .river
        let harbor = place.theme == .village
        if !sea {
            for i in 0..<2 {
                let y = 165 + Double(i) * 18
                shape(
                    [[0, y - 53], [132, y - 80, 321, y + 40, 540, y - 58], [540, 235], [0, 235]],
                    i == 0 ? leaf : ink)
            }
        }
        if river {
            for direction in [1.0, -1.0] {
                transform(direction > 0 ? 0 : 540, 0) {
                    context.scaleBy(x: direction, y: 1)
                    shape(
                        [[0, 69], [47, 30, 63, 66, 83, 91], [128, 43, 146, 180, 230, 204], [0, 207]], leaf)
                    shape(
                        [[0, 89], [50, 55, 61, 157, 98, 178], [114, 129, 123, 191, 177, 204], [0, 207]], ink)
                }
            }
        }
        let horizon: Double = sea ? 167 : 203
        let water = night ? 0x35658d : (sunset ? 0xb76158 : 0x208a91)
        gradient(box(0, horizon, 540, 351 - horizon), [night ? stone : 0xbce1ca, water, ink])
        for i in 0..<380 {
            let y = random(horizon, 350)
            let x = i % 3 == 0 ? (light == .morning ? 124 : 392) + random(-30, 30) : random(0, 540)
            fill(
                oval(x, y, random(1, 19), random(0.25, 0.9)), i % 3 == 0 ? sand : paper, random(0.12, 0.7))
        }
        if harbor {
            for i in 0..<12 {
                let x = Double(i) * 48
                house(x, 203, scale: random(0.9, 1.64))
                fill(oval(x, 211, 24, 6), paper, 0.28)
            }
        }
        if place.motif.contains("桥") || place.features.contains("石拱") {
            let path = curve([[-20, 219], [178, 81, 363, 115, 560, 218]])
            stroke(path, ink, 15)
            stroke(path, paper, 3)
        }
        if place.motif.contains("塔") || place.motif == "五亭桥" {
            if sea {
                shape([[138, 194], [151, 78], [165, 78], [177, 194]], paper)
                rect(142, 101, 31, 17, 0xc04e2a)
                rect(145, 65, 26, 21, ink)
                rect(149, 68, 18, 12, sand)
                shape([[139, 64], [158, 47], [177, 64]], ink)
                glow(158, 72, 29, 0xffce6f, 0.6)
            } else {
                transform(173, 191, 1.08) { pavilion(0, 0, levels: 5) }
            }
        }
        if sea || place.motif == "金沙丘" {
            shape([[0, 241], [112, 187, 400, 354, 540, 255], [540, 350], [0, 350]], paper)
            shape([[0, 244], [112, 188, 400, 358, 540, 259], [540, 350], [0, 350]], sand)
            if sea && (place.motif.contains("椰") || place.name == "亚龙湾") {
                palm(95, 298, 1)
                palm(31, 318, 0.76)
            }
        }
        if place.motif.contains("船") || place.accents.contains(where: { $0.contains("船") }) {
            transform(351, 248, 0.73) {
                shape([[-63, -12], [-39, 11, 37, 11, 60, -12]], ink)
                shape([[0, -90], [-43, -18], [0, -18]], paper)
                shape([[4, -76], [4, -18], [40, -18]], sand)
            }
        }
        if place.motif == "荷花" || place.motif == "荷叶" {
            for i in 0..<21 {
                let x = random(0, 540)
                let y = random(272, 354)
                fill(oval(x, y, random(22, 53), random(6, 13)), i % 2 == 0 ? ink : leaf)
            }
            for x in [93.0, 221, 368] {
                line([[x, 311], [x, 257]], leaf, 3)
                lotus(x, 262, 0.83, 0xe76276, 0xffd1c6)
            }
        }
        if place.motif == "白鹭" || place.motif == "候鸟" || place.motif == "飞鸟" {
            for i in 0..<7 { bird(52 + Double(i) * 57, random(161, 231), random(0.85, 1.65), paper, -10) }
        }
    }

    func lotus(_ x: Double, _ y: Double, _ scale: Double, _ outer: Int, _ inner: Int) {
        transform(x, y, scale) {
            for angle in [-65.0, 65, -34, 34, 0] {
                transform(0, 0, 1, angle) {
                    let path = curve([[0, 0], [-18, -18, -14, -36, 0, -55], [14, -36, 18, -18, 0, 0]])
                    gradient(path, [inner, outer])
                    stroke(path, outer, 1.6)
                }
            }
        }
    }

    func palm(_ x: Double, _ y: Double, _ scale: Double) {
        transform(x, y, scale) {
            line([[0, 0], [-21, -118, 38, -196]], ink, 10)
            for i in 0..<10 {
                transform(37, -194, 1, Double(i) * 35) {
                    shape([[0, 0], [18, -25, 69, -31, 96, 5], [66, -7, 36, 9, 0, 0]], ink)
                }
            }
        }
    }
}
