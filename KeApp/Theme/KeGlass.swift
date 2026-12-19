import SwiftUI

/// 117：她要「玻璃质感」。用 iOS 26 系统自带的液态玻璃（会跟着底下的东西实时折射），
/// 再照小红书那篇「放生一块液态玻璃」的思路，左上、右下各压一道亮边，让玻璃有厚度。
/// 素笺页里选三档：纸感（不透明，跟以前一样）/ 轻玻璃（默认）/ 浮光（最透）。
/// 有字的地方（抽屉、卡片）纸色垫得厚一点，免得字看不清；系统开了「降低透明度」就一律回纸感。
/// 127：她说滑聊天又卡又晕。iOS 26 的液态玻璃浮在滚动的记录上，每一帧都要重新折射底下的内容，
/// 这里改成系统自带的 .ultraThinMaterial（UIKit 导航栏/底栏那种模糊，系统优化过）+ 一层纸色。
/// 三档还在，另加一条「玻璃透度」滑杆：透度 = 底下的东西透出来多少，纸色 = 1 − 透度（有字的表面不低于 minPaper）。
enum KeGlassLevel: Int, CaseIterable, Identifiable {
    case paper = 0, light = 1, float = 2
    static let storageKey = "ke.glass.level"
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .paper: "纸感"
        case .light: "轻玻璃"
        case .float: "浮光"
        }
    }
    var caption: String {
        switch self {
        case .paper: "不透，跟纸一样"
        case .light: "透一点，看得到底下"
        case .float: "最透，字少的地方最好看"
        }
    }
}

/// 127：「玻璃透度」0–1。三档只是把滑杆拨到固定位置。
enum KeGlassClarity {
    static let storageKey = "ke.glass.clarity"
    /// 默认照设计稿：浮栏薄薄一层纸色，底下的字看得到、糊开
    static let defaultValue = 0.75

    static func preset(_ level: KeGlassLevel) -> Double {
        switch level {
        case .paper: 0
        case .light: 0.55
        case .float: 0.85
        }
    }

    static func clamp(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : defaultValue
    }

    /// 纸色垫多厚：1 − 透度，有字的表面不低于 minPaper
    static func paperOpacity(clarity: Double, minPaper: Double) -> Double {
        max(minPaper, 1 - clamp(clarity))
    }

    /// 以前在素笺里明确点过某一档的，换成那一档的透度；没点过的（一直用默认）走新默认。只搬一次。
    nonisolated static func migrate(_ defaults: UserDefaults) {
        guard defaults.object(forKey: storageKey) == nil else { return }
        guard let raw = defaults.object(forKey: KeGlassLevel.storageKey) as? Int,
              let level = KeGlassLevel(rawValue: raw) else { return }
        defaults.set(preset(level), forKey: storageKey)
    }
}

/// 11-27 她又想要「iOS 原生的玻璃质感」。127 退掉液态玻璃是因为气泡、卡片一屏几十块都在折射；
/// 这回只给几块浮着的「框」用（底栏、聊天顶栏和输入栏、设置抽屉），气泡和卡片照旧走模糊+纸色。
/// 素笺里有开关「原生液态玻璃」，真机滑着卡就关掉，立刻回到 127 的样子。
enum KeNativeGlass {
    static let storageKey = "ke.glass.native"
    static let defaultValue = true
}

/// 12-19 照 CompanionChatUI 那套可选材质：系统液态玻璃分三种——
/// 柔和（regular，带一层纸色，就是 11-27 以来的样子）/ 清透（clear，不染色，底下看得最清楚）/ 染色清透（clear 再染纸色）。
/// 输入栏、顶栏、底栏、抽屉共用一档；柯的气泡单独一档（见 `KeBubbleGlass`）。
enum KeGlassMaterial: String, CaseIterable, Identifiable {
    case regular, clear, clearTint
    static let storageKey = "ke.glass.material"
    static let defaultValue = KeGlassMaterial.clearTint
    var id: String { rawValue }
    var title: String {
        switch self {
        case .regular: "柔和"
        case .clear: "清透"
        case .clearTint: "染色"
        }
    }

    /// 真正交给系统的那块玻璃。tint 是染上去的颜色（纸色或她选的气泡色），opacity 已经算好。
    @available(iOS 26.0, *)
    func glass(tint: Color) -> Glass {
        switch self {
        case .regular: Glass.regular.tint(tint)
        case .clear: Glass.clear
        case .clearTint: Glass.clear.tint(tint)
        }
    }
}

/// 12-19 柯的气泡也能挂液态玻璃了（127 退掉过，因为一屏几十块折射会卡；这回做成可选，卡就点「不用」回到原来的平色）。
/// 染色用的是她自己在聊天气泡颜色里选的那个色，不是纸色——她定的颜色不动。
enum KeBubbleGlass: String, CaseIterable, Identifiable {
    case off, regular, clear, clearTint
    static let storageKey = "ke.glass.bubble.material"
    static let defaultValue = KeBubbleGlass.regular
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: "不用"
        case .regular: "柔和"
        case .clear: "清透"
        case .clearTint: "染色"
        }
    }
    var material: KeGlassMaterial? {
        switch self {
        case .off: nil
        case .regular: .regular
        case .clear: .clear
        case .clearTint: .clearTint
        }
    }
}

struct KeGlass<S: InsettableShape>: View {
    let shape: S
    /// 有字的表面，纸色至少垫这么多
    var minPaper: Double = 0.35
    /// 只有浮着的框传 true：iOS 26 上用系统液态玻璃
    var native: Bool = false
    /// 气泡传自己那档，不跟输入栏那档走
    var materialOverride: KeGlassMaterial? = nil
    /// 气泡传她选的气泡色来染；不传就染纸色
    var tintOverride: Color? = nil
    @AppStorage(KeGlassClarity.storageKey) private var clarity = KeGlassClarity.defaultValue
    @AppStorage(KeNativeGlass.storageKey) private var nativeOn = KeNativeGlass.defaultValue
    @AppStorage(KeGlassMaterial.storageKey) private var material = KeGlassMaterial.defaultValue.rawValue
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var paper: Color { CamelliaPalette.resolve(savedPalette).paper }

    var body: some View {
        KeGlassFill(shape: shape, paper: paper,
                    clarity: reduceTransparency ? 0 : KeGlassClarity.clamp(clarity), minPaper: minPaper,
                    native: native && nativeOn,
                    material: materialOverride ?? KeGlassMaterial(rawValue: material) ?? KeGlassMaterial.defaultValue,
                    tint: tintOverride)
    }
}

/// 真正画玻璃的那一块（素笺里的预览也用它）：一层系统模糊 + 纸色 + 左上右下两道亮边。
/// 透度为 0 就是实心纸，连模糊都不挂。
struct KeGlassFill<S: InsettableShape>: View {
    let shape: S
    let paper: Color
    let clarity: Double
    var minPaper: Double = 0.35
    var native: Bool = false
    var material: KeGlassMaterial = KeGlassMaterial.defaultValue
    /// 染色用什么色：不传就是纸色
    var tint: Color? = nil

    var body: some View {
        if clarity <= 0.001 {
            shape.fill(tint ?? paper)
        } else if native, #available(iOS 26.0, *) {
            // 系统液态玻璃自己有亮边和折射，不再叠那两道描边；纸色（或她的气泡色）当染色，透度越高染得越淡
            let paperOpacity = KeGlassClarity.paperOpacity(clarity: clarity, minPaper: minPaper)
            Color.clear
                .glassEffect(material.glass(tint: (tint ?? paper).opacity(paperOpacity * 0.6)), in: shape)
                .allowsHitTesting(false)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(paper.opacity(KeGlassClarity.paperOpacity(clarity: clarity, minPaper: minPaper)))
                // 左上亮、右下一点反光，中间几乎没有：像玻璃的厚度
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.8), location: 0),
                            .init(color: .white.opacity(0.1), location: 0.35),
                            .init(color: .white.opacity(0.0), location: 0.6),
                            .init(color: .white.opacity(0.4), location: 1),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            }
        }
    }
}

/// 素笺页里选玻璃那一块：三档 + 一条「玻璃透度」滑杆 + 一块跟着变的预览
struct KeGlassPicker: View {
    @AppStorage(KeGlassClarity.storageKey) private var clarity = KeGlassClarity.defaultValue
    @AppStorage(KeNativeGlass.storageKey) private var nativeOn = KeNativeGlass.defaultValue
    @AppStorage(KeGlassMaterial.storageKey) private var material = KeGlassMaterial.defaultValue.rawValue
    @AppStorage(KeBubbleGlass.storageKey) private var bubbleMaterial = KeBubbleGlass.defaultValue.rawValue
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var paper: Color { CamelliaPalette.resolve(savedPalette).paper }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("玻璃质感").font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.primary)
            if #available(iOS 26.0, *) {
                // 12-19 照 CompanionChatUI：两行材质，柯的气泡一行、输入栏和浮栏一行；分段控件自己不显示标题，所以左边写一个字头
                HStack(spacing: 12) {
                    Text("柯的气泡").font(Ink.song(15)).foregroundStyle(Ink.primary).frame(width: 64, alignment: .leading)
                    Picker("柯的气泡", selection: $bubbleMaterial) {
                        ForEach(KeBubbleGlass.allCases) { option in Text(option.title).tag(option.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!nativeOn)
                    .opacity(nativeOn ? 1 : 0.45)
                }
                HStack(spacing: 12) {
                    Text("输入栏").font(Ink.song(15)).foregroundStyle(Ink.primary).frame(width: 64, alignment: .leading)
                    Picker("输入栏与浮栏", selection: $material) {
                        ForEach(KeGlassMaterial.allCases) { option in Text(option.title).tag(option.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!nativeOn)
                    .opacity(nativeOn ? 1 : 0.45)
                }
                Toggle(isOn: $nativeOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("原生液态玻璃").font(Ink.song(16)).foregroundStyle(Ink.primary)
                        Text("底栏、顶栏、输入栏和抽屉用苹果自己的玻璃；滑着卡就关掉").font(.system(size: 11)).foregroundStyle(Ink.secondary)
                    }
                }
                .tint(Ink.accent)
            }
            HStack(spacing: 10) {
                ForEach(KeGlassLevel.allCases) { level in
                    let value = KeGlassClarity.preset(level)
                    let selected = abs(KeGlassClarity.clamp(clarity) - value) < 0.01
                    Button { clarity = value } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(level.label).font(Ink.song(16)).foregroundStyle(Ink.primary)
                            Text(level.caption).font(.system(size: 11)).foregroundStyle(Ink.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                        .background { KeGlassPreview(clarity: value, paper: paper) }
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(selected ? Ink.accent : Ink.line.opacity(0.6), lineWidth: selected ? 1.6 : 0.8)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("玻璃质感：\(level.label)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            KeDrawerSlider(
                title: "玻璃透度",
                value: Binding(get: { KeGlassClarity.clamp(clarity) }, set: { clarity = KeGlassClarity.clamp($0) }),
                range: 0...1,
                valueText: "\(Int((KeGlassClarity.clamp(clarity) * 100).rounded()))%"
            )
            livePreview
            Text(reduceTransparency
                 ? "系统开了「降低透明度」，这些地方现在都是实心纸。"
                 : "作用在底部页签、聊天的顶栏和输入栏、设置抽屉、小本子的卡片上；字不会跟着变透。")
                .font(.system(size: 12)).foregroundStyle(Ink.secondary)
        }
    }

    /// 底下垫几行字，上面压一枚和聊天顶栏一样的胶囊：拖滑杆时看得到透出来多少
    private var livePreview: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("今天忙完了，终于能坐一会儿。")
                Text("那就靠着吧，我一直在听。")
                Text("晚上想吃什么？")
            }
            .font(.system(size: 13))
            .foregroundStyle(Ink.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            Text("柯")
                .font(Ink.song(16))
                .foregroundStyle(Ink.primary)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background {
                    KeGlassFill(shape: Capsule(), paper: paper,
                                clarity: reduceTransparency ? 0 : KeGlassClarity.clamp(clarity), minPaper: 0.2)
                }
                .padding(.horizontal, 22)
        }
        .frame(height: 74)
        .background(
            LinearGradient(colors: [Ink.periodFill, paper, Ink.keFill], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("玻璃透度预览")
    }
}

/// 选项卡片自己就用那一档画，选之前就看得到样子
private struct KeGlassPreview: View {
    let clarity: Double
    let paper: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack {
            LinearGradient(colors: [Ink.periodFill, paper, Ink.keFill], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(shape)
            KeGlassFill(shape: shape, paper: paper, clarity: clarity, minPaper: 0)
        }
    }
}
