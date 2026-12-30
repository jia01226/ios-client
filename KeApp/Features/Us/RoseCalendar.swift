import SwiftUI

/// 「我们」02 玫瑰水光。只作用于日历，不改变聊天和「柯的」的主题色。
enum RoseInk {
    static let paper = Color(hex: 0xFFFDFC)
    static let cream = Color(hex: 0xFAF4EE)
    static let title = Color(hex: 0x3B3047)
    static let selected = title
    static let figure = title
    static let caption = Color(hex: 0x765364)
    static let inactive = caption
    static let monthControl = caption
    static let reminder = caption
    static let time = caption
    static let turn = caption
    static let week = Color(hex: 0x836373)
    static let past = Color(hex: 0x746071)
    static let entry = Color(hex: 0x995366)
    static let range = Color(hex: 0xFBEBEE)
    static let today = Color(hex: 0xF0CFD6)
    static let rose = Color(hex: 0xD98C96)
    static let active = Color(hex: 0xC79855)
    static let pin = active
    static let timeline = active.opacity(0.34)
    static let separator = rose.opacity(0.42)

    static func dateColor(_ day: Date) -> Color {
        day < .now && !Calendar.current.isDateInToday(day) ? past : title
    }
}

/// 按每行自己的位置算进度；末尾的统计即使滚动余量不足 160pt，也能完全显现。
struct RoseRevealSample: Equatable {
    let opacity: CGFloat
    let settled: CGFloat
    static let clear = Self(opacity: 0, settled: 0)
    static let visible = Self(opacity: 1, settled: 1)
    static func smooth(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
    static func sample(visibleDepth: CGFloat, endDepth: CGFloat, column: Int = 0) -> Self {
        let start = 5 + CGFloat(column) * 10
        let distance = max(1, min(160, endDepth - start - 12 + CGFloat(column) * 4))
        let depth = visibleDepth - start
        return Self(opacity: smooth(depth / distance), settled: smooth(depth / min(60, distance)))
    }
}

private struct RoseThreadKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var roseThread: CGFloat {
        get { self[RoseThreadKey.self] }
        set { self[RoseThreadKey.self] = newValue }
    }
}

struct RoseThread: View {
    @Environment(\.roseThread) private var progress
    var body: some View {
        Rectangle().fill(RoseInk.timeline).frame(width: 0.7)
            .scaleEffect(y: RoseRevealSample.smooth((progress - 0.12) / 0.88), anchor: .top)
    }
}

private struct RoseReveal: ViewModifier {
    let column: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.floatingDockInset) private var dock
    @State private var sample = RoseRevealSample.clear
    @State private var hold: CGFloat = 0

    func body(content: Content) -> some View {
        let immediate = voiceOver || reduced
        let progress = immediate ? 1 : sample.opacity + (sample.settled - sample.opacity) * hold
        let inset = dock
        content
            .environment(\.roseThread, progress)
            .opacity(progress)
            .allowsHitTesting(progress > 0.12)
            .onGeometryChange(for: RoseRevealSample.self) { geometry in
                guard !immediate,
                      let view = geometry.bounds(of: .named("us-shift-viewport")),
                      let content = geometry.bounds(of: .named("us-calendar-content"))
                else { return .visible }
                return .sample(visibleDepth: view.maxY - inset, endDepth: content.maxY - inset, column: column)
            } action: { next in
                sample = next
                if next.opacity == 0 || next.opacity == 1 { hold = 0 }
            }
            // 慢滑停在半途，让已经露出的几行补足对比度；回滑时仍由距离控制。
            .task(id: sample) {
                guard !immediate, sample.opacity > 0, sample.opacity < sample.settled, hold < 1 else { return }
                do { try await Task.sleep(for: .milliseconds(115)) } catch { return }
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.26)) { hold = 1 }
            }
    }
}

extension View {
    func roseReveal(column: Int = 0) -> some View { modifier(RoseReveal(column: column)) }
}
