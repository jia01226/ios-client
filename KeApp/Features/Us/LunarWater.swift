import SwiftUI
import MetalKit

/// The header owns its own drawing clock. No SwiftUI state changes per frame.
struct LunarArtwork: View {
    let width: CGFloat
    let visible: Bool
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var rendererReady = false
    private var s: CGFloat { width / 426 }

    // Resolve each layer in source coordinates before SwiftUI scales and clips the scene.
    private static func region(_ r: CGRect) -> UIImage {
        guard let image = UIImage(named: "LunarCamellia")?.cgImage else { return UIImage() }
        let k = CGFloat(image.width) / 426
        guard let piece = image.cropping(to: r.applying(CGAffineTransform(scaleX: k, y: k)).integral)
        else { return UIImage() }
        return UIImage(cgImage: piece)
    }
    private static let sea = region(CGRect(x: 0, y: 245, width: 426, height: 181))

    private var water: some View {
        ZStack(alignment: .topLeading) {
            Image(uiImage: Self.sea).resizable().interpolation(.high)
            if rendererReady && !reduced {
                LunarSurface(active: visible && scene == .active)
            }
        }
        .frame(width: width, height: 181*s)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                     .init(color: .black, location: 0.10),
                                     .init(color: .black, location: 0.87),
                                     .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        // 和网页的 426pt 水面使用同一个花心、镜像和偏移，花与水中倒影一起走。
        .scaleEffect(x: -0.99, y: 0.99, anchor: UnitPoint(x: 155.4/426, y: 99/181))
        .offset(x: 141*s)
        .background(LinearGradient(colors: [Color(hex: 0xF8E7E9), Color(hex: 0xF3D8D9), RoseInk.paper],
                                   startPoint: .top, endPoint: .bottom))
        .clipped()
        .saturation(0.94).contrast(0.99)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                     .init(color: .black, location: 0.38),
                                     .init(color: .black, location: 0.74),
                                     .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [RoseInk.cream.opacity(0.74), Color(hex: 0xFFF9F9), RoseInk.paper],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            water.offset(y: 140*s)
            // 只让玫瑰色落在远水上，花的白边和金蕊保持原色。
            ZStack {
                RoseInk.rose.opacity(0.14).blendMode(.color)
                EllipticalGradient(colors: [RoseInk.today.opacity(0.55), .clear],
                                   center: UnitPoint(x: 0.54, y: 0.4), startRadiusFraction: 0, endRadiusFraction: 0.61)
                EllipticalGradient(colors: [RoseInk.rose.opacity(0.30), .clear],
                                   center: UnitPoint(x: 0.89, y: 0.45), startRadiusFraction: 0, endRadiusFraction: 0.46)
            }
            .mask(EllipticalGradient(colors: [.clear, .black],
                                     center: UnitPoint(x: 296/426, y: 220/321),
                                     startRadiusFraction: 0.06, endRadiusFraction: 0.2))
            EllipticalGradient(colors: [Color(hex: 0xFFF9F8), Color(hex: 0xFFF9F8).opacity(0.82), .clear],
                               center: UnitPoint(x: 0.08, y: 0.51), startRadiusFraction: 0, endRadiusFraction: 0.46)
        }
        .frame(width: width, height: 321*s, alignment: .topLeading)
        .clipped()
        .compositingGroup()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.80), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: reduced) {
            guard !reduced, !rendererReady else { return }
            // Keep the original still visible during cold compilation rather than blocking the tab transition.
            let ready = await Task.detached(priority: .userInitiated) { LunarPipeline.shared != nil }.value
            if !Task.isCancelled { rendererReady = ready }
        }
    }
}

final class LunarPipeline {
    static let shared = LunarPipeline()
    let state: MTLRenderPipelineState
    let texture: MTLTexture
    let queue: MTLCommandQueue
    init?() {
        guard let gpu = MTLCreateSystemDefaultDevice(), let commands = gpu.makeCommandQueue(),
              let art = UIImage(named: "LunarCamellia")?.cgImage else { return nil }
        do {
            let library = try gpu.makeLibrary(source: LunarShader.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "tideVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "tideSurface")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            state = try gpu.makeRenderPipelineState(descriptor: descriptor)
            texture = try MTKTextureLoader(device: gpu).newTexture(cgImage: art, options: [.SRGB: false])
            queue = commands
        } catch {
            #if DEBUG
            print("Lunar surface unavailable:", error)
            #endif
            return nil
        }
    }
}

private struct LunarSurface: UIViewRepresentable {
    let active: Bool

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: LunarPipeline.shared?.state.device)
        view.isUserInteractionEnabled = false
        view.isPaused = true
        view.autoResizeDrawable = false
        view.drawableSize = CGSize(width: 852, height: 362)
        view.preferredFramesPerSecond = 30
        view.delegate = context.coordinator
        view.isOpaque = false
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.isHidden = LunarPipeline.shared == nil
        return view
    }
    func makeCoordinator() -> Renderer { Renderer() }

    func updateUIView(_ view: MTKView, context: Context) {
        let play = active && LunarPipeline.shared != nil
        if view.isPaused == play {
            context.coordinator.last = nil
            view.isPaused = !play
        }
    }
    static func dismantleUIView(_ view: MTKView, coordinator: Renderer) {
        view.isPaused = true
        view.delegate = nil
    }
    final class Renderer: NSObject, MTKViewDelegate {
        var last: CFTimeInterval?
        private var phase: Float = 0
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard view.window != nil, let pipeline = LunarPipeline.shared,
                  let command = pipeline.queue.makeCommandBuffer(),
                  let pass = view.currentRenderPassDescriptor, let frame = view.currentDrawable,
                  let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
            let now = CACurrentMediaTime()
            if let last { phase += Float(min(now - last, 0.067)) }
            last = now
            encoder.setRenderPipelineState(pipeline.state)
            encoder.setFragmentTexture(pipeline.texture, index: 0)
            encoder.setFragmentBytes(&phase, length: MemoryLayout<Float>.size, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            command.present(frame)
            command.commit()
        }
    }
}
