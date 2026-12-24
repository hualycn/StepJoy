import CoreGraphics
import Foundation

nonisolated extension TravelPainter {
    func postcard(_ art: TravelArtwork, _ image: CGImage) {
        rect(0, 0, 540, 422, paper)
        transform(12, 348) {
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: 516, height: 336))
        }
        let title = place.name
        label(title, 154, 374, 22, 263, 0x14423e)
        label("步 里    ·    " + art.subtitle, 154, 402, 13, 258, 0x77664c)
        line([[302, 364], [302, 406]], 0xb6a685, 1)
        for i in 0..<3 {
            let y = Double(i) * 6 + 376
            line(
                [[325, y], [349, y - 12, 369, y + 10, 392, y], [411, y - 10, 422, y + 10, 443, y]],
                0xae7542, 1.2)
        }
        transform(473, 384, 1, -9) {
            stroke(oval(0, 0, 29), 0xad492a, 1.6)
            stroke(oval(0, 0, 25), 0xad492a, 0.7)
            label(light.title, 0, 0, 15, 40, 0xad492a)
            star(0, -16, 3, 0xad492a)
            star(0, 16, 3, 0xad492a)
        }
    }

    func seal(_ art: TravelArtwork) {
        let finish = art.kind == .finish
        let tone: Int
        switch place.theme {
        case .lake, .village, .forest, .meadow: tone = 0x1b6957
        case .desert: tone = 0xb15a21
        case .alpine, .coast, .river: tone = 0x356180
        case .city, .ancient: tone = 0xb13f2a
        }
        let pigment = finish ? 0xb13f2a : tone
        transform(120, 120) {
            fill(oval(0, 0, 115), paper)
            stroke(oval(0, 0, 109), pigment, 4)
            stroke(oval(0, 0, 101), pigment, 1.6)
            for j in 0..<60 {
                transform(0, 0, 1, Double(j) * 6) { line([[0, -96], [0, -93]], pigment, 1.2) }
            }
            label(finish ? "全 线 完 成" : "S T E P J O Y", 0, -69, 14, 118, pigment)
            if finish {
                shape([[-3, 10], [-39, -22], [-30, -32], [-4, -10], [41, -47], [53, -35]], pigment)
            } else if place.motif == "骆驼" {
                transform(-3, -18, 1.25) { camelMotif(pigment) }
            } else if place.motif == "夯土城墙" || place.motif == "崖窟" {
                desertRelic(pigment, paper)
            } else if place.motif == "荷花" || place.motif == "荷叶" {
                lotus(0, 14, 1.17, pigment, paper)
            } else if place.motif == "灯塔" {
                shape([[-19, 14], [-11, -32], [11, -32], [19, 14]], pigment)
                rect(-16, -37, 32, 5, pigment)
                rect(-9, -47, 18, 9, pigment)
                shape([[-13, -48], [0, -54], [13, -48]], pigment)
                for y in [-20.0, -6] { line([[-11, y], [11, y - 5]], paper, 5) }
                for x in [-1.0, 1] { line([[x * 17, -42], [x * 46, -39]], pigment, 2) }
            } else if place.motif.contains("桥") {
                line([[-59, 8], [-3, -63, 59, 8]], pigment, 10)
                line([[0, -25], [0, 7]], pigment, 6)
                for y in [5.0, 12] {
                    line([[-43, y], [-29, y - 4, -16, y + 4, 0, y], [16, y - 4, 29, y + 4, 43, y]], pigment, 2)
                }
            } else if place.motif.contains("塔") || place.motif == "九层楼" {
                for i in 0..<4 {
                    let w = 43.0 - Double(i) * 6
                    let y = 11.0 - Double(i) * 15
                    rect(-w * 0.5, y - 12, w, 14, pigment)
                    shape([[-w, y - 15], [0, y - 7, w, y - 15], [w - 9, y - 8], [-w + 9, y - 8]], pigment)
                    rect(-2, y - 6, 4, 5, paper)
                }
                line([[0, -41], [0, -55]], pigment, 3)
            } else if place.theme == .ancient {
                shape(
                    [[-62, -23], [-21, -22, 0, -45], [21, -22, 62, -23], [47, -16], [-47, -16]], pigment)
                for j in -3...3 { rect(Double(j) * 13 - 3, -15, 6, 29, pigment) }
            } else if place.theme == .city {
                for j in -3...3 {
                    let height = random(21, 57)
                    rect(Double(j) * 14 - 6, 16 - height, 12, height, pigment)
                }
            } else if [.coast, .lake, .river, .village].contains(place.theme) {
                shape([[-40, -5], [39, -5], [26, 5], [-26, 5]], pigment)
                shape([[-3, -51], [-30, -10], [-3, -10]], pigment)
                shape([[2, -43], [2, -10], [27, -10]], pigment)
                bird(41, -34, 0.95, pigment, 9)
                bird(54, -23, 0.6, pigment, -5)
                for x in [-42.0, -12, 18] {
                    line([[x, 11], [x + 6, 5, x + 17, 17, x + 30, 11]], pigment, 2.4)
                }
            } else if place.theme == .desert || place.theme == .meadow {
                fill(oval(-18, -30, 14), pigment)
                shape([[-67, 10], [-26, -24, 5, -24, 65, 10], [14, 11], [-23, -5, -55, 10]], pigment)
                shape([[-45, 13], [15, -2, 27, -42, 62, -22], [24, -21, 28, 17, -45, 13]], pigment)
                bird(14, -37, 1, pigment, 8)
            } else {
                shape([[-62, 12], [-30, -28], [-14, -10], [12, -49], [62, 12]], pigment)
                shape([[-9, -10], [12, -43], [38, -9], [16, -22], [18, -12], [9, -24]], paper)
            }
            line([[-66, 19], [66, 19]], pigment, 2)
            label(finish ? art.subtitle : place.name, 0, 45, 22, 141, pigment)
            star(0, 75, 6, pigment)
            for _ in 0..<450 {
                let x = random(-107, 107)
                let y = random(-107, 107)
                if x * x + y * y < 11500 { rect(x, y, 1, 1.3, paper, 0.68) }
            }
        }
    }
}
