import CoreGraphics
import Foundation

nonisolated extension TravelPainter {
    func medal(_ art: TravelArtwork) {
        let mileage = art.kind == .mileage
        let color = mileage ? 0x17655f : 0xa34029
        let gold = 0xc88126
        transform(120, 120) {
            fill(oval(0, 0, 113), paper)
            stroke(oval(0, 0, 109), color, 4)
            stroke(oval(0, 0, 102), gold, 1.5)
            for i in 0..<36 {
                transform(0, 0, 1, Double(i) * 10) { fill(oval(0, -96, 1.2), color) }
            }
            label(mileage ? "K M" : "S T E P J O Y", 0, -68, 13, 117, color)
            if mileage {
                shape([[-43, -23], [-19, -47], [-9, -36], [6, -54], [39, -23]], color)
                label(art.place.components(separatedBy: " ").first ?? "", 0, 6, 45, 140, color)
                label("公 里", 0, 47, 20, 100, color)
            } else {
                let points = (0..<10).map { i -> [Double] in
                    let a = Double(i) * Double.pi / 5
                    let r: Double = i % 2 == 0 ? 36 : 17
                    return [sin(a) * r, -cos(a) * r - 15]
                }
                shape(points, gold)
                for sign in [-1.0, 1] {
                    for i in 0..<5 {
                        let a = Double(i)
                        transform(sign * (46 + 12 * sin(a * 0.8)), 12 - a * 12, 1, sign * (36 - a * 18)) {
                            fill(oval(0, 0, 3, 7), color)
                        }
                    }
                }
                label(art.place, 0, 43, 21, 133, color)
            }
            star(0, 74, 6, gold)
        }
    }
}
