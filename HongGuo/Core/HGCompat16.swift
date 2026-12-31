import SwiftUI
import UIKit

// iOS 16 兼容层（fork 新增）：上游最低 iOS 18.4，这里把 iOS 17/18 的 SwiftUI API
// 逐个垫回 iOS 16。调用点统一改成 hg 前缀，高版本系统仍走系统实现，iOS 16 走等价或降级实现。
// 合并上游时新出现的 hg 前缀冲突以本文件为准。

extension Animation {
    /// iOS 17 的 .snappy
    static var hgSnappy: Animation { .spring(response: 0.35, dampingFraction: 0.85) }
    static func hgSnappy(duration: Double, extraBounce: Double = 0) -> Animation {
        .spring(response: duration, dampingFraction: max(0.5, 0.85 - extraBounce))
    }
    /// iOS 17 的 .spring(duration:bounce:)
    static func hgSpring(duration: Double, bounce: Double = 0) -> Animation {
        .spring(response: duration, dampingFraction: max(0.5, 1 - bounce))
    }
}

extension View {
    /// iOS 18 的 toolbarVisibility；iOS 16 用 toolbar(_:for:)
    @ViewBuilder func hgToolbarVisibility(_ visibility: Visibility, for placement: ToolbarPlacement) -> some View {
        if #available(iOS 18.0, *) {
            toolbarVisibility(visibility, for: placement)
        } else {
            toolbar(visibility, for: placement)
        }
    }

    /// iOS 18 的 toolbarBackgroundVisibility；iOS 16 用 toolbarBackground(_:for:)
    @ViewBuilder func hgToolbarBackgroundVisibility(_ visibility: Visibility, for placement: ToolbarPlacement) -> some View {
        if #available(iOS 18.0, *) {
            toolbarBackgroundVisibility(visibility, for: placement)
        } else {
            toolbarBackground(visibility, for: placement)
        }
    }

    /// iOS 17 的 toolbarColorScheme；iOS 16 标签栏本就隐藏，直接跳过
    @ViewBuilder func hgToolbarColorScheme(_ scheme: ColorScheme?, for placement: ToolbarPlacement) -> some View {
        if #available(iOS 17.0, *) {
            toolbarColorScheme(scheme, for: placement)
        } else {
            self
        }
    }

    /// iOS 17 的 safeAreaPadding；iOS 16 用普通 padding 占位
    @ViewBuilder func hgSafeAreaPadding(_ edges: Edge.Set, _ length: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            safeAreaPadding(edges, length)
        } else {
            padding(edges, length)
        }
    }

    /// iOS 16.4 的 scrollBounceBehavior；iOS 16.0–16.3 跳过（默认可弹）
    @ViewBuilder func hgScrollBounceBehavior(_ behavior: HGScrollBounceBehavior, axes: Axis.Set = [.vertical, .horizontal]) -> some View {
        if #available(iOS 16.4, *) {
            scrollBounceBehavior(behavior.system, axes: axes)
        } else {
            self
        }
    }

    /// iOS 16.4 的 presentationBackground；iOS 16.0–16.3 用系统默认面板底
    @ViewBuilder func hgPresentationBackground<S: ShapeStyle>(_ style: S) -> some View {
        if #available(iOS 16.4, *) {
            presentationBackground(style)
        } else {
            self
        }
    }

    @ViewBuilder func hgPresentationBackground<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if #available(iOS 16.4, *) {
            presentationBackground(content: content)
        } else {
            self
        }
    }

    /// iOS 17 的 scrollClipDisabled；iOS 16 无等价物，跳过（内容按原样裁剪）
    @ViewBuilder func hgScrollClipDisabled() -> some View {
        if #available(iOS 17.0, *) {
            scrollClipDisabled()
        } else {
            self
        }
    }

    /// iOS 17 的 contentTransition(.symbolEffect(.replace))
    @ViewBuilder func hgContentTransitionSymbolReplace() -> some View {
        if #available(iOS 17.0, *) {
            contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }

    /// iOS 17 的双参数 onChange（含 initial:）
    func hgOnChange<V: Equatable>(of value: V, initial: Bool = false,
                                  _ action: @escaping (V, V) -> Void) -> some View {
        modifier(HGOnChangeModifier(value: value, initial: initial, action: action))
    }

    /// iOS 18 的 onGeometryChange
    func hgOnGeometryChange<V: Equatable>(for type: V.Type,
                                          of transform: @escaping (GeometryProxy) -> V,
                                          action: @escaping (V) -> Void) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { action(transform(proxy)) }
                    .onChange(of: transform(proxy)) { action($0) }
            }
        }
    }

    /// iOS 17 的 navigationDestination(item:)；iOS 16 用 isActive 的 NavigationLink 程序化推进
    @ViewBuilder func hgNavigationDestination<Item: Hashable, Destination: View>(
        item: Binding<Item?>,
        @ViewBuilder destination: @escaping (Item) -> Destination
    ) -> some View {
        if #available(iOS 17.0, *) {
            navigationDestination(item: item, destination: destination)
        } else {
            background {
                NavigationLink(isActive: Binding(
                    get: { item.wrappedValue != nil },
                    set: { if !$0 { item.wrappedValue = nil } }
                )) {
                    if let value = item.wrappedValue { destination(value) }
                } label: {
                    EmptyView()
                }
                .hidden()
            }
        }
    }

    /// iOS 17 的 sensoryFeedback(_:trigger:)
    func hgSensoryFeedback<T: Equatable>(_ feedback: HGSensoryFeedback, trigger: T) -> some View {
        hgOnChange(of: trigger) { _, _ in feedback.play() }
    }

    /// iOS 17 的 sensoryFeedback(trigger:_:)
    func hgSensoryFeedback<T: Equatable>(trigger: T,
                                         _ feedback: @escaping (T, T) -> HGSensoryFeedback?) -> some View {
        hgOnChange(of: trigger) { old, new in feedback(old, new)?.play() }
    }
}

enum HGScrollBounceBehavior {
    case basedOnSize, always, never
    @available(iOS 16.4, *)
    var system: ScrollBounceBehavior {
        switch self {
        case .basedOnSize: .basedOnSize
        case .always: .always
        case .never: .basedOnSize   // 系统没有 never，内容不满屏时不弹最接近
        }
    }
}

private struct HGOnChangeModifier<V: Equatable>: ViewModifier {
    let value: V
    let initial: Bool
    let action: (V, V) -> Void
    @State private var previous: V?
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .onChange(of: value) { new in
                action(previous ?? new, new)
                previous = new
            }
            .onAppear {
                if initial, !appeared { action(value, value) }
                appeared = true
                previous = value
            }
    }
}

/// iOS 17 的 SensoryFeedback（只覆盖本 App 用到的几种）
struct HGSensoryFeedback {
    enum Weight { case light, medium, heavy }
    private enum Kind { case selection, impact(Weight, Double), success, warning, error }
    private let kind: Kind
    private init(_ kind: Kind) { self.kind = kind }

    static var selection: HGSensoryFeedback { .init(.selection) }
    static var success: HGSensoryFeedback { .init(.success) }
    static var warning: HGSensoryFeedback { .init(.warning) }
    static var error: HGSensoryFeedback { .init(.error) }
    static func impact(weight: Weight = .medium, intensity: Double = 1) -> HGSensoryFeedback {
        .init(.impact(weight, intensity))
    }

    func play() {
        switch kind {
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        case .impact(let weight, let intensity):
            let style: UIImpactFeedbackGenerator.FeedbackStyle = switch weight {
            case .light: .light
            case .medium: .medium
            case .heavy: .heavy
            }
            UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// iOS 17 的 ContentUnavailableView（只覆盖 title + systemImage 一种用法）
struct ContentUnavailableView: View {
    let title: String
    let systemImage: String
    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - iOS 16 竖滑分页（替代 scrollTargetBehavior + scrollPosition）

/// 放在 ScrollView 内容的 background 里：找到承载的 UIScrollView，打开 pagingEnabled，
/// 用 KVO 把当前页报回 selection；selection 被外部改动时滚到对应页。
struct HGPagingProbe<ID: Hashable>: UIViewRepresentable {
    let ids: [ID]
    @Binding var selection: ID?
    var onMoving: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        v.coordinator = context.coordinator
        context.coordinator.update(ids: ids, selection: $selection, onMoving: onMoving)
        return v
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        context.coordinator.update(ids: ids, selection: $selection, onMoving: onMoving)
        uiView.attach()
    }

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }
        func attach() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let coordinator else { return }
                var p = superview
                while let x = p, !(x is UIScrollView) { p = x.superview }
                if let sv = p as? UIScrollView { coordinator.attach(sv) }
            }
        }
    }

    final class Coordinator: NSObject {
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        private var ids: [ID] = []
        private var selection: Binding<ID?>?
        private var onMoving: ((Bool) -> Void)?
        private var lastReported: ID?
        private var moving = false
        /// 程序化滚动（外部改 selection，如播完自动切下集）的目标页。
        /// 滚动途中 KVO 报的还是旧页/中间页，若照常写回 selection，界面会以为用户翻回去了
        /// 而切回旧集，滚动落到新页又报新集再切回来——上下跳闪、下集播不起来。
        /// 故程序化滚动期间抑制位置回报，落到目标页（或用户抓屏、超时兜底）才解除。
        private var programmaticTarget: ID?
        private var programmaticGen = 0
        /// 单次拖动的起始页：一次上下滑最多跨一集。pagingEnabled 只保证松手停在页边界，
        /// 慢拖时内容跟着手指能一口气拖过好几集（真机反馈），故拖动中把偏移钳在起始页 ±1 页内。
        private var dragStartPage: Int?
        private var clampingDrag = false
        /// 转屏（bounds 高度变化）窗口：偏移还没按新页高换算，报出的页码是错的
        /// （真机：转横屏报页 41→34，视口停在非当前页、opacity=0 整屏黑、有声无画）。
        /// 窗口内抑制报页，等布局稳定后强制对齐当前页。
        private var lastBoundsHeight: CGFloat = 0
        private var resizeSuppressUntil = Date.distantPast
        private var resizeGen = 0

        func update(ids: [ID], selection: Binding<ID?>, onMoving: ((Bool) -> Void)?) {
            self.ids = ids
            self.selection = selection
            self.onMoving = onMoving
            if let t = programmaticTarget, !ids.contains(t) { programmaticTarget = nil }
            syncToSelection(animated: true)
        }

        func attach(_ sv: UIScrollView) {
            if scrollView === sv { syncToSelection(animated: false); return }
            scrollView = sv
            sv.isPagingEnabled = true
            sv.decelerationRate = .fast
            sv.scrollsToTop = false
            observation = sv.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                self?.offsetChanged(sv)
            }
            syncToSelection(animated: false)
        }

        private func syncToSelection(animated: Bool) {
            if Date() < resizeSuppressUntil { return }   // 转屏对齐由 realignAfterResize 负责
            guard let sv = scrollView, let sel = selection?.wrappedValue,
                  sel != lastReported, let idx = ids.firstIndex(of: sel),
                  sv.bounds.height > 0, !sv.isDragging, !sv.isDecelerating else { return }
            let target = CGFloat(idx) * sv.bounds.height - sv.adjustedContentInset.top
            lastReported = sel
            guard abs(sv.contentOffset.y - target) > 1 else { programmaticTarget = nil; return }
            programmaticTarget = sel
            programmaticGen += 1
            HGTrace.log("pager 程序滚动 -> \(sel) fromY=\(Int(sv.contentOffset.y)) pageH=\(Int(sv.bounds.height)) animated=\(animated)")
            let gen = programmaticGen
            if animated, !moving {
                // 先报 moving 让邻页保持可见，免得切集瞬间旧页被透明化闪黑
                moving = true
                let cb = onMoving
                DispatchQueue.main.async { cb?(true) }
            }
            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: target), animated: animated)
            // 兜底：动画被内容尺寸变化等打断、停在半路不再报位置时，超时直接对齐目标页并解除抑制
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                guard let self, self.programmaticGen == gen, self.programmaticTarget == sel,
                      let sv = self.scrollView, !sv.isDragging,
                      let idx = self.ids.firstIndex(of: sel), sv.bounds.height > 0 else { return }
                HGTrace.log("pager 程序滚动超时对齐 -> \(sel) y=\(Int(sv.contentOffset.y))")
                self.programmaticTarget = nil
                self.lastReported = sel
                let target = CGFloat(idx) * sv.bounds.height - sv.adjustedContentInset.top
                if abs(sv.contentOffset.y - target) > 1 {
                    sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: target), animated: false)
                }
            }
        }

        private func offsetChanged(_ sv: UIScrollView) {
            guard sv.bounds.height > 0, !ids.isEmpty else { return }
            if lastBoundsHeight > 0, abs(sv.bounds.height - lastBoundsHeight) > 1 {
                HGTrace.log("pager 转屏页高 \(Int(lastBoundsHeight)) -> \(Int(sv.bounds.height))，抑制报页并对齐当前页")
                resizeSuppressUntil = Date().addingTimeInterval(0.8)
                programmaticTarget = nil
                programmaticGen += 1
                dragStartPage = nil
                resizeGen += 1
                let gen = resizeGen
                for delay in [0.15, 0.5] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                        guard let self, self.resizeGen == gen else { return }
                        self.realignAfterResize()
                    }
                }
            }
            lastBoundsHeight = sv.bounds.height
            if Date() < resizeSuppressUntil, !sv.isDragging {
                reportMoving(sv, raw: (sv.contentOffset.y + sv.adjustedContentInset.top) / sv.bounds.height,
                             page: min(max(Int(((sv.contentOffset.y + sv.adjustedContentInset.top) / sv.bounds.height).rounded()), 0), ids.count - 1))
                return
            }
            if sv.isDragging, programmaticTarget == nil, !clampingDrag {
                if dragStartPage == nil {
                    dragStartPage = lastReported.flatMap { ids.firstIndex(of: $0) }
                        ?? min(max(Int(((sv.contentOffset.y + sv.adjustedContentInset.top) / sv.bounds.height).rounded()), 0), ids.count - 1)
                }
                if let start = dragStartPage {
                    let h = sv.bounds.height
                    let minY = CGFloat(max(start - 1, 0)) * h - sv.adjustedContentInset.top
                    let maxY = CGFloat(min(start + 1, ids.count - 1)) * h - sv.adjustedContentInset.top
                    let y = sv.contentOffset.y
                    if y < minY || y > maxY {
                        HGTrace.log("pager 拖动钳制 start=\(start) y=\(Int(y)) 范围=\(Int(minY))...\(Int(maxY))")
                        clampingDrag = true
                        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: min(max(y, minY), maxY)), animated: false)
                        clampingDrag = false
                        return
                    }
                }
            } else if !sv.isDragging {
                dragStartPage = nil
            }
            let raw = (sv.contentOffset.y + sv.adjustedContentInset.top) / sv.bounds.height
            let page = min(max(Int(raw.rounded()), 0), ids.count - 1)
            let id = ids[page]
            if let target = programmaticTarget {
                if sv.isDragging {
                    // 用户中途抓屏：程序化滚动作废，恢复正常回报
                    HGTrace.log("pager 程序滚动被抓屏取消 target=\(target) raw=\(String(format: "%.2f", raw))")
                    programmaticTarget = nil
                    programmaticGen += 1
                } else {
                    // 程序化滚动途中：只报 moving，不把旧页/中间页写回 selection
                    if id == target, abs(raw - CGFloat(page)) <= 0.01 {
                        HGTrace.log("pager 程序滚动落到 \(target)")
                        programmaticTarget = nil
                        lastReported = target
                    }
                    reportMoving(sv, raw: raw, page: page)
                    return
                }
            }
            if id != lastReported {
                HGTrace.log("pager 滚动报页 \(id) raw=\(String(format: "%.2f", raw)) drag=\(sv.isDragging) decel=\(sv.isDecelerating)")
                lastReported = id
                if selection?.wrappedValue != id {
                    DispatchQueue.main.async { [weak self] in self?.selection?.wrappedValue = id }
                }
            }
            reportMoving(sv, raw: raw, page: page)
        }

        /// 转屏后把偏移强制对齐当前页（lastReported，selection 可能已被错位页码污染）
        private func realignAfterResize() {
            guard let sv = scrollView, !sv.isDragging, sv.bounds.height > 0,
                  let target = lastReported ?? selection?.wrappedValue,
                  let idx = ids.firstIndex(of: target) else { return }
            let y = CGFloat(idx) * sv.bounds.height - sv.adjustedContentInset.top
            if abs(sv.contentOffset.y - y) > 1 {
                HGTrace.log("pager 转屏对齐 -> \(target) y=\(Int(sv.contentOffset.y)) -> \(Int(y))")
                sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: y), animated: false)
            }
            if selection?.wrappedValue != target {
                DispatchQueue.main.async { [weak self] in self?.selection?.wrappedValue = target }
            }
        }

        private func reportMoving(_ sv: UIScrollView, raw: CGFloat, page: Int) {
            let nowMoving = sv.isDragging || sv.isDecelerating
                || abs(raw - CGFloat(page)) > 0.01
            if nowMoving != moving {
                moving = nowMoving
                let cb = onMoving
                DispatchQueue.main.async { cb?(nowMoving) }
            }
        }
    }
}

// MARK: - iOS 16 滚动偏移探针（替代 onScrollGeometryChange）

/// 放在 ScrollView 内容的 background 里，回调 contentOffset.y + 顶部内边距。
struct HGScrollOffsetProbe: UIViewRepresentable {
    let action: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        v.coordinator = context.coordinator
        return v
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        context.coordinator.action = action
        uiView.attach()
    }

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }
        func attach() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let coordinator else { return }
                var p = superview
                while let x = p, !(x is UIScrollView) { p = x.superview }
                if let sv = p as? UIScrollView { coordinator.attach(sv) }
            }
        }
    }

    final class Coordinator: NSObject {
        var action: (CGFloat) -> Void
        private weak var scrollView: UIScrollView?
        private var observation: NSKeyValueObservation?
        init(action: @escaping (CGFloat) -> Void) { self.action = action }

        func attach(_ sv: UIScrollView) {
            guard scrollView !== sv else { return }
            scrollView = sv
            observation = sv.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                guard let self else { return }
                let y = sv.contentOffset.y + sv.adjustedContentInset.top
                DispatchQueue.main.async { self.action(y) }
            }
        }
    }
}
