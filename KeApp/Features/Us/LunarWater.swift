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
        // 镜像前在原图右侧渐隐，镜像后把留白让给左侧纪念日数字。
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.58),
                                     .init(color: .black.opacity(0.73), location: 0.75),
                                     .init(color: .clear, location: 0.98)],
                             startPoint: .leading, endPoint: .trailing))
        .scaleEffect(x: -1, y: 1)
        .offset(x: 29*s)
        .clipped()
        .saturation(0.85)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                     .init(color: .black, location: 0.31),
                                     .init(color: .black, location: 0.75),
                                     .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoseInk.paper
            water.offset(y: 135*s)
            // 只在数字下面衬同色纸，不再给天空、远水或倒影染粉。
            RadialGradient(stops: [.init(color: RoseInk.paper, location: 0.04),
                                   .init(color: RoseInk.paper.opacity(0.91), location: 0.40),
                                   .init(color: RoseInk.paper.opacity(0), location: 1)],
                           center: .center, startRadius: 0, endRadius: 190*s)
                .frame(width: 380*s, height: 380*s)
                .scaleEffect(x: 1, y: 120.0/190.0)
                .position(x: 38*s, y: 162*s)
        }
        .frame(width: width, height: 321*s, alignment: .topLeading)
        .clipped()
        .compositingGroup()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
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
