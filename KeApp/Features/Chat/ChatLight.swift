import SwiftUI

/// 解码成功后才显影。白光和模糊的图片共同向上揭开，保持缩略图与点击区域不动。
struct PhotoVeil: View {
    let image: UIImage
    @State private var finished = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let y = finished ? -12.0 : size.height + 8
            ZStack(alignment: .top) {
                ZStack {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: size.width, height: size.height).blur(radius: 10)
                    LinearGradient(colors: [KeColor.accentSoft, CallPearl.blue.opacity(0.5), CallPearl.pink.opacity(0.6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .mask(alignment: .top) {
                    Rectangle().frame(height: max(0, y)).blur(radius: 4)
                }
                Capsule().fill(LinearGradient(colors: [.clear, .white, .white, .clear],
                                               startPoint: .leading, endPoint: .trailing))
                    .frame(height: 2).shadow(color: .white, radius: 6).shadow(color: .white, radius: 2)
                    .offset(y: y)
            }
        }
        .onAppear {
            withAnimation(.timingCurve(0.46, 0.03, 0.23, 1, duration: 1.32).delay(0.10)) { finished = true }
        }
    }
}

/// 拆分进度由通话引擎驱动；波纹是视觉节奏，不读取音频、不改变录音链路。
struct CallLight: View {
    let phase: KeCallEngine.Phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var arrived = false
    private var listening: Bool { phase == .listening }
    private var waiting: Bool { phase == .waiting }
    private var speaking: Bool { phase == .speaking }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/30, paused: reduced || scenePhase != .active)) { clock in
            let t = reduced ? 0 : clock.date.timeIntervalSinceReferenceDate
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [CallPearl.violet.opacity(0.27),
                                                          CallPearl.pink.opacity(0.13), .clear],
                                                 center: .center, startRadius: 10, endRadius: 136))
                    ForEach(0..<3, id: \.self) { i in
                        let r = reduced ? 0.4 : (t * (speaking ? 0.64 : 0.38) + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                        Circle().stroke(CallPearl.rose.opacity(0.23 * (1-r)), lineWidth: 1)
                            .scaleEffect(0.54 + 0.44 * r)
                    }
                    ForEach(0..<3, id: \.self) { i in
                        let a = 2 * Double.pi * Double(i) / 3 - 0.3 + 0.33 * sin(t * 1.6)
                        let d = listening ? 64.0 + 4 * cos(t * 2 + Double(i)) : 0.0
                        let hue = [CallPearl.blue, CallPearl.pink, CallPearl.violet][i]
                        Pearl(hue: hue, t: t + Double(i)).frame(width: 76, height: 76)
                            .scaleEffect(listening ? 1 : 0.02).offset(x: cos(a) * d, y: sin(a) * d)
                            .opacity(listening ? 1 : 0)
                    }
                    Pearl(hue: CallPearl.blue, t: t)
                        .frame(width: 144, height: 144)
                        .scaleEffect(listening ? 0.03 : (waiting ? 0.75 : 1) + sin(t * (speaking ? 6.5 : 2.4)) * (speaking ? 0.077 : 0.035))
                        .opacity(listening ? 0 : 1)
                }
                .aspectRatio(1, contentMode: .fit)
                .scaleEffect(arrived || reduced ? 1 : 0.42)
                .animation(reduced ? nil : .spring(response: 0.46, dampingFraction: 0.78), value: phase)
                HStack(spacing: 4) {
                    ForEach(0..<17, id: \.self) { i in
                        let power = 1 - abs(8 - Double(i))/9
                        let wave = reduced ? 0.5 : 0.55 + 0.45 * sin(t * 9 + 1.77 * Double(i))
                        Capsule().fill(CallPearl.rose.opacity(0.32 + 0.60 * power))
                            .frame(width: 4, height: 4 + power * wave * (listening || speaking ? 26 : 10))
                    }
                }.frame(height: 32)
            }
        }
        .onAppear { withAnimation(ChatMotion.spring(reduced)) { arrived = true } }
        .accessibilityHidden(true)
    }
}

private struct Pearl: View {
    let hue: Color
    let t: Double
    var body: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [hue, CallPearl.pink, CallPearl.violet, hue],
                                          center: .center, angle: .degrees(t.truncatingRemainder(dividingBy: 12) * 30)))
            Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.93), location: 0),
                                                  .init(color: .white.opacity(0.14), location: 0.7),
                                                  .init(color: .white.opacity(0.71), location: 1)],
                                         center: .center, startRadius: 1, endRadius: 72))
            Circle().stroke(.white.opacity(0.9), lineWidth: 1.5)
            Circle().trim(from: 0.58, to: 0.71)
                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .scaleEffect(0.82).blur(radius: 1.8)
        }
        .shadow(color: hue.opacity(0.32), radius: 12, y: 6)
    }
}
