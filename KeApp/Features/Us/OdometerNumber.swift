import SwiftUI

// 12-03 她：「我想要的是滑动计数」——「我们」页首的天数像里程表：每一位是一条竖着的数字带，
// 从 0 往上滑到今天的数，个位滑得最多、停得最晚。一天只滑第一次；切到别的纪念日也滑一次。
// 不是纯数字（「今天」）就照原样写字。系统开了「减弱动态效果」或 animate=false，直接停在结果上。

struct OdometerNumber: View {
    let text: String
    let font: Font
    let color: Color
    let animate: Bool

    var body: some View {
        if !text.isEmpty, text.allSatisfy(\.isASCIIDigit) {
            let digits = text.compactMap { $0.wholeNumberValue }
            HStack(spacing: 0) {
                ForEach(Array(digits.enumerated()), id: \.offset) { index, digit in
                    let place = digits.count - 1 - index          // 0 是个位
                    let loops = place == 0 ? 2 : (place == 1 ? 1 : 0)
                    OdometerDigit(
                        strip: Array(0...(loops * 10 + digit)).map { $0 % 10 },
                        font: font, color: color, animate: animate,
                        duration: 0.9 + Double(place) * 0.35
                    )
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
        } else {
            Text(text).font(font).foregroundStyle(color)
        }
    }
}

private struct OdometerDigit: View {
    let strip: [Int]
    let font: Font
    let color: Color
    let animate: Bool
    let duration: Double

    @State private var height: CGFloat = 0
    @State private var landed: Bool

    init(strip: [Int], font: Font, color: Color, animate: Bool, duration: Double) {
        self.strip = strip; self.font = font; self.color = color; self.animate = animate; self.duration = duration
        _landed = State(initialValue: !animate)   // 不滑的时候一出来就停在结果上，不闪一下 0
    }

    var body: some View {
        // 一个看不见的「0」撑出一位数的大小；数字带叠在它上面，超出的剪掉
        Text("0").font(font).monospacedDigit().hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                let first = height == 0
                height = h
                guard first else { return }
                // 量到高度以后再起步，不然第一帧按 0 高度算，看不到滑的过程
                guard animate else { return }
                DispatchQueue.main.async {
                    withAnimation(.timingCurve(0.2, 0.7, 0.2, 1, duration: duration)) { landed = true }
                }
            }
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(Array(strip.enumerated()), id: \.offset) { _, d in
                        Text("\(d)").font(font).monospacedDigit().foregroundStyle(color)
                            .frame(height: height)
                    }
                }
                .offset(y: landed ? -CGFloat(strip.count - 1) * height : 0)
            }
            .clipped()
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
