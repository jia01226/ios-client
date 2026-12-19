// 12-12 她要的：新消息从说话那一侧斜着滑进来，上面的气泡跟着同一条曲线一起被顶上去，不跳。
// 搬自 https://github.com/Elias-0202/BubbleArrival（Sources/BubbleArrival/BubbleArrival.swift）。
// 12-19 改了一处：加 `outgoingFromComposer`，你发出去的那几行（单行、多行都算）从输入栏那儿起飞，不是从下一行顶上来。
// 许可：PolyForm Noncommercial License 1.0.0 — https://polyformproject.org/licenses/noncommercial/1.0.0
// Required Notice: Copyright (c) 2026 Celeste & Atlas

import UIKit

/// Message arrival motion for a chat list built on `UICollectionView`.
///
/// A new bubble does not fade in on its own while the rows above jump: every visible cell
/// moves on one shared curve, so the newcomer and the rows it pushes travel together and
/// never touch. Optionally the newcomer also slides in from its speaker's side and fades up.
///
/// Usage (list pinned to the newest message at the bottom):
/// ```swift
/// let before = animator.capture()
/// dataSource.apply(snapshot, animatingDifferences: false)
/// collectionView.layoutIfNeeded()
/// scrollToBottom()                       // keep the list pinned, without animation
/// animator.animate(from: before, entering: newIDs, side: { id in id.isMine ? .trailing : .leading })
/// ```
/// Call `animate(from:entering: [])` after a row merely changed height (a receipt line,
/// a late image size) and the list will glide instead of jumping. Call `stop()` when the
/// user starts dragging.
public final class BubbleArrivalAnimator<ItemID: Hashable> {

    public enum Style {
        /// Straight push, 0.26 s.
        case push
        /// Slide from the speaker's side and fade up, 0.26 s.
        case slide
        /// Same as `.slide`, 0.32 s.
        case slowSlide
    }

    /// Which side a row belongs to. `.leading` is the other person, `.trailing` is you.
    public enum Side { case leading, trailing }

    /// Visible cell positions taken before the data changed.
    public struct Positions {
        fileprivate var screenY: [ItemID: CGFloat] = [:]
    }

    public var style: Style = .slowSlide
    /// Horizontal start offset as a fraction of the bubble width.
    public var slideFraction: CGFloat = 0.25
    /// Opacity at the first frame of a slide; it reaches 1 at `fadeEnd` of the progress.
    public var fadeFrom: Float = 0.35
    public var fadeEnd: Double = 0.6
    /// Vertical gap between rows, used only when no old row is visible to measure the push.
    public var rowSpacing: CGFloat = 6
    /// Outgoing rows start beside the composer, including every row of a multiline send.
    public var outgoingFromComposer = false

    private weak var collectionView: UICollectionView?
    private let itemID: (IndexPath) -> ItemID?
    private var start: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0.26

    private static var keyY: String { "bubbleArrival.y" }
    private static var keyX: String { "bubbleArrival.x" }
    private static var keyFade: String { "bubbleArrival.fade" }

    /// - Parameter itemID: maps an index path to your item identifier
    ///   (for a diffable data source: `{ dataSource.itemIdentifier(for: $0) }`).
    public init(collectionView: UICollectionView, itemID: @escaping (IndexPath) -> ItemID?) {
        self.collectionView = collectionView
        self.itemID = itemID
    }

    /// Step 1 — before applying new data. Reads the on-screen (presentation) position of
    /// every visible cell, so a change that lands mid-animation continues from where the
    /// eye actually sees each row.
    public func capture() -> Positions {
        var p = Positions()
        guard let list = collectionView else { return p }
        let offset = list.contentOffset.y
        for cell in list.visibleCells {
            guard let path = list.indexPath(for: cell), let id = itemID(path) else { continue }
            p.screenY[id] = (cell.layer.presentation() ?? cell.layer).position.y - offset
        }
        return p
    }

    /// Step 2 — after the new data is applied, laid out and the offset settled.
    ///
    /// - Parameters:
    ///   - entering: rows that just arrived (live messages, a typing indicator). Rows loaded
    ///     from history should not be listed; they simply appear.
    ///   - side: which side an entering row slides in from; `nil` means push only.
    ///   - bubbleWidth: width of the bubble inside the cell; defaults to 60 % of the cell.
    public func animate(from before: Positions,
                        entering: Set<ItemID> = [],
                        side: (ItemID) -> Side? = { _ in nil },
                        bubbleWidth: ((UICollectionViewCell, ItemID) -> CGFloat?)? = nil) {
        guard let list = collectionView, !UIAccessibility.isReduceMotionEnabled,
              !list.isDragging, !list.isDecelerating else { stop(); return }
        list.layoutIfNeeded()
        let now = CACurrentMediaTime()
        let running = now < start + duration
        if !entering.isEmpty {
            start = now
            duration = style == .slowSlide ? 0.32 : 0.26
        } else if !running {
            start = now
            duration = 0.26
        }
        let progress = Self.curve(min(1, max(0, (now - start) / duration)))
        guard progress < 0.9999 else { return }

        let offset = list.contentOffset.y
        var cells: [(UICollectionViewCell, ItemID)] = []
        for cell in list.visibleCells {
            if let path = list.indexPath(for: cell), let id = itemID(path) { cells.append((cell, id)) }
        }
        // How far the old rows travel; newcomers travel the same distance so they never collide.
        let push: CGFloat = cells.lazy.compactMap { cell, id in
            before.screenY[id].map { $0 + offset - cell.layer.position.y }
        }.first ?? entering.reduce(0) { sum, id in
            sum + (cells.first { $0.1 == id }?.0.bounds.height ?? 0) + rowSpacing
        }

        let timing = Self.timing
        for (cell, id) in cells {
            let end = cell.layer.position.y
            let startY: CGFloat
            if let was = before.screenY[id] { startY = was + offset }
            else if entering.contains(id) {
                if outgoingFromComposer, side(id) == .trailing {
                    startY = list.contentOffset.y + list.bounds.height - cell.bounds.height / 2
                } else {
                    startY = end + push
                }
            }
            else { continue }
            if abs(startY - end) < 0.5 && cell.layer.animation(forKey: Self.keyY) == nil { continue }

            let y = CABasicAnimation(keyPath: "position.y")
            // Rebase onto the shared timeline: at `now` this evaluates to `startY`.
            y.fromValue = end + (startY - end) / CGFloat(1 - progress)
            y.toValue = end
            y.beginTime = cell.layer.convertTime(start, from: nil)
            y.duration = duration
            y.fillMode = .backwards
            y.timingFunction = timing
            cell.layer.add(y, forKey: Self.keyY)

            guard entering.contains(id), style != .push, let s = side(id) else { continue }
            let width = bubbleWidth?(cell, id) ?? cell.bounds.width * 0.6
            let x = CABasicAnimation(keyPath: "position.x")
            x.fromValue = cell.layer.position.x + (s == .trailing ? 1 : -1) * width * slideFraction
            x.toValue = cell.layer.position.x
            x.beginTime = y.beginTime
            x.duration = duration
            x.fillMode = .backwards
            x.timingFunction = timing
            cell.layer.add(x, forKey: Self.keyX)

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            let from = Double(fadeFrom), end01 = fadeEnd
            fade.values = (0...32).map { step in from + (1 - from) * min(1, Self.curve(Double(step) / 32) / end01) }
            fade.beginTime = y.beginTime
            fade.duration = duration
            fade.fillMode = .backwards
            cell.layer.add(fade, forKey: Self.keyFade)
        }
    }

    /// Drop every running arrival animation (call when the user starts dragging).
    public func stop() {
        start = 0
        for cell in collectionView?.visibleCells ?? [] {
            cell.layer.removeAnimation(forKey: Self.keyY)
            cell.layer.removeAnimation(forKey: Self.keyX)
            cell.layer.removeAnimation(forKey: Self.keyFade)
        }
    }

    /// cubic-bezier(0.3, 0.3, 0.4, 1)
    public static var timing: CAMediaTimingFunction { CAMediaTimingFunction(controlPoints: 0.3, 0.3, 0.4, 1) }

    /// Progress of `timing` at time fraction `x` (solved numerically).
    static func curve(_ x: Double) -> Double {
        if x <= 0 || x >= 1 { return min(1, max(0, x)) }
        func bezier(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        var lo = 0.0, hi = 1.0
        for _ in 0..<20 {
            let mid = (lo + hi) / 2
            if bezier(mid, 0.3, 0.4) < x { lo = mid } else { hi = mid }
        }
        return bezier((lo + hi) / 2, 0.3, 1)
    }
}
