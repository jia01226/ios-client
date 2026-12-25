import SwiftUI

private struct BloomSpaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var bloomSpace: Namespace.ID? {
        get { self[BloomSpaceKey.self] }
        set { self[BloomSpaceKey.self] = newValue }
    }
}

/// 06 的两段透明渲染序列：同一朵花，固定花心，花缘逐层外翻。只保留最近用到的解码帧。
struct CamelliaBloom: View, Animatable {
    enum Motion { case date, menu }
    let motion: Motion
    var phase: Double
    @Environment(\.bloomSpace) private var space
    @Environment(\.accessibilityReduceMotion) private var reduced
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    private static let frames: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    private var frame: UIImage {
        let fold = reduced ? 0 : abs(sin(.pi * phase))
        let key = motion == .date ? "dew-\(Int((28 * fold).rounded()))" : "veil-\(48 - Int((48 * fold).rounded()))"
        if let frame = Self.frames.object(forKey: key as NSString) { return frame }
        guard let path = Bundle.main.path(forResource: key, ofType: "webp"),
              let image = UIImage(contentsOfFile: path) else { return UIImage() }
        let frame = image.preparingForDisplay() ?? image
        Self.frames.setObject(frame, forKey: key as NSString, cost: Int(frame.size.width * frame.size.height * 4))
        return frame
    }

    var body: some View {
        let image = Image(uiImage: frame).resizable().scaledToFit()
            .rotationEffect(.degrees(motion == .menu && !reduced ? phase * 5 - 11 : -11))
            .accessibilityHidden(true)
        if let space, !reduced {
            image.matchedGeometryEffect(id: "camellia06", in: space)
        } else {
            image
        }
    }
}
