// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

extension NSPasteboard.PasteboardType {
    static let tinaMenuBarLayoutItem = Self("com.tina.utils.menu-bar-layout-item")
}

// MARK: - Item Descriptor

/// Immutable snapshot describing one tile inside an AppKit layout bar strip.
struct MenuBarLayoutTileDescriptor: Equatable {
    let id: String
    let displayName: String
    let statusText: String?
    let isLive: Bool
    let isPinned: Bool
    let preview: MenuBarOrganizerItemPreview?

    var tooltipSummary: String {
        if let statusText, !statusText.isEmpty {
            return "\(displayName) (\(statusText))"
        }
        return displayName
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
            && lhs.displayName == rhs.displayName
            && lhs.statusText == rhs.statusText
            && lhs.isLive == rhs.isLive
            && lhs.isPinned == rhs.isPinned
            && lhs.preview?.isMenuBarCapture == rhs.preview?.isMenuBarCapture
            && lhs.preview?.naturalSize == rhs.preview?.naturalSize
            && lhs.preview?.image === rhs.preview?.image
    }
}

// MARK: - Shared Coordinator

/// Coordinates live cross-section dragging, external refresh locking, and the
/// single instant hover tooltip across the Visible, Hidden, and Always Hidden
/// layout bars. Modeled on Ice's AppKit LayoutBarContainer architecture.
@MainActor
final class MenuBarLayoutBarCoordinator: ObservableObject {
    @Published var targetedSection: MenuBarOrganizerSection?
    @Published var isDragging = false

    private var containers: [MenuBarOrganizerSection: WeakContainer] = [:]
    let tooltip = MenuBarLayoutTooltipPanel()

    var onCommitOrder: (([String], [String], [String]) -> Void)?
    var onMoveToSection: ((String, MenuBarOrganizerSection) -> Void)?
    var onShiftItem: ((String, Int) -> Void)?
    var onRemoveOffline: ((String) -> Void)?

    private struct WeakContainer {
        weak var value: MenuBarLayoutBarContainer?
    }

    func register(_ container: MenuBarLayoutBarContainer, for section: MenuBarOrganizerSection) {
        containers[section] = WeakContainer(value: container)
    }

    func container(for section: MenuBarOrganizerSection) -> MenuBarLayoutBarContainer? {
        containers[section]?.value
    }

    func beginDrag() {
        tooltip.hide()
        isDragging = true
    }

    func commitDrag() {
        targetedSection = nil
        let visibleIDs = orderedMovableIDs(in: .visible)
        let hiddenIDs = orderedMovableIDs(in: .hidden)
        let alwaysHiddenIDs = orderedMovableIDs(in: .alwaysHidden)
        isDragging = false
        onCommitOrder?(visibleIDs, hiddenIDs, alwaysHiddenIDs)
    }

    func cancelDrag(source: MenuBarLayoutBarItemView) {
        targetedSection = nil
        // Remove from any container it may have entered during the cancelled drag.
        for section in MenuBarOrganizerSection.allCases {
            if let container = containers[section]?.value,
               let idx = container.arrangedViews.firstIndex(of: source) {
                container.shouldAnimateNextLayoutPass = false
                container.arrangedViews.remove(at: idx)
            }
        }
        // Reinsert at its original container and index.
        if let (oldContainer, oldIndex) = source.oldContainerInfo {
            oldContainer.shouldAnimateNextLayoutPass = false
            let clampedIndex = min(max(0, oldIndex), oldContainer.arrangedViews.count)
            oldContainer.arrangedViews.insert(source, at: clampedIndex)
        }
        isDragging = false
    }

    func hideTooltip() {
        tooltip.hide()
    }

    private func orderedMovableIDs(in section: MenuBarOrganizerSection) -> [String] {
        guard let container = containers[section]?.value else { return [] }
        return container.arrangedViews
            .filter { !$0.descriptor.isPinned }
            .map(\.descriptor.id)
    }
}

// MARK: - SwiftUI Bridge

struct MenuBarLayoutBarRepresentable: NSViewRepresentable {
    let section: MenuBarOrganizerSection
    let tiles: [MenuBarLayoutTileDescriptor]
    let backdrop: MenuBarOrganizerBackdrop
    let strings: MenuBarOrganizerStrings
    @ObservedObject var coordinator: MenuBarLayoutBarCoordinator

    func makeNSView(context: Context) -> MenuBarLayoutBarScrollView {
        let scrollView = MenuBarLayoutBarScrollView(
            section: section,
            coordinator: coordinator,
            backdrop: backdrop,
            strings: strings
        )
        scrollView.update(tiles: tiles, backdrop: backdrop, strings: strings)
        return scrollView
    }

    func updateNSView(_ nsView: MenuBarLayoutBarScrollView, context: Context) {
        nsView.update(tiles: tiles, backdrop: backdrop, strings: strings)
    }
}

// MARK: - LayoutBarScrollView (modeled on Ice)

final class MenuBarLayoutBarScrollView: NSScrollView {
    private let paddingView: MenuBarLayoutBarPaddingView
    private weak var coordinator: MenuBarLayoutBarCoordinator?

    init(section: MenuBarOrganizerSection,
         coordinator: MenuBarLayoutBarCoordinator,
         backdrop: MenuBarOrganizerBackdrop,
         strings: MenuBarOrganizerStrings) {
        self.coordinator = coordinator
        self.paddingView = MenuBarLayoutBarPaddingView(
            section: section,
            coordinator: coordinator,
            backdrop: backdrop,
            strings: strings
        )
        super.init(frame: .zero)

        hasHorizontalScroller = true
        horizontalScroller = HorizontalScroller()
        autohidesScrollers = true
        verticalScrollElasticity = .none
        horizontalScrollElasticity = .none
        drawsBackground = false
        documentView = paddingView
        translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            paddingView.heightAnchor.constraint(equalTo: contentView.heightAnchor),
            paddingView.widthAnchor.constraint(greaterThanOrEqualTo: contentView.widthAnchor),
            paddingView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(tiles: [MenuBarLayoutTileDescriptor],
                backdrop: MenuBarOrganizerBackdrop,
                strings: MenuBarOrganizerStrings) {
        paddingView.update(tiles: tiles, backdrop: backdrop, strings: strings)
    }

    override func accessibilityChildren() -> [Any]? {
        paddingView.arrangedViews
    }

    override func scrollWheel(with event: NSEvent) {
        coordinator?.hideTooltip()
        super.scrollWheel(with: event)
    }

    final class HorizontalScroller: NSScroller {
        override static var isCompatibleWithOverlayScrollers: Bool { true }

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            controlSize = .mini
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}

// MARK: - LayoutBarPaddingView (Drop Destination)

final class MenuBarLayoutBarPaddingView: NSView {
    private let container: MenuBarLayoutBarContainer
    private weak var coordinator: MenuBarLayoutBarCoordinator?
    let section: MenuBarOrganizerSection

    var arrangedViews: [MenuBarLayoutBarItemView] {
        container.arrangedViews
    }

    init(section: MenuBarOrganizerSection,
         coordinator: MenuBarLayoutBarCoordinator,
         backdrop: MenuBarOrganizerBackdrop,
         strings: MenuBarOrganizerStrings) {
        self.section = section
        self.coordinator = coordinator
        self.container = MenuBarLayoutBarContainer(
            section: section,
            coordinator: coordinator,
            backdrop: backdrop,
            strings: strings
        )
        super.init(frame: .zero)
        addSubview(container)

        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            container.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 8),
            leadingAnchor.constraint(lessThanOrEqualTo: container.leadingAnchor, constant: -8),
        ])

        registerForDraggedTypes([.tinaMenuBarLayoutItem])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(tiles: [MenuBarLayoutTileDescriptor],
                backdrop: MenuBarOrganizerBackdrop,
                strings: MenuBarOrganizerStrings) {
        container.update(tiles: tiles, backdrop: backdrop, strings: strings)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        coordinator?.targetedSection = section
        return container.updateArrangedViewsForDrag(with: sender, phase: .entered)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        coordinator?.targetedSection = section
        autoScrollIfNearEdges(sender)
        return container.updateArrangedViewsForDrag(with: sender, phase: .updated)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if coordinator?.targetedSection == section {
            coordinator?.targetedSection = nil
        }
        if let sender {
            container.updateArrangedViewsForDrag(with: sender, phase: .exited)
        }
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        if coordinator?.targetedSection == section {
            coordinator?.targetedSection = nil
        }
        container.updateArrangedViewsForDrag(with: sender, phase: .ended)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSource is MenuBarLayoutBarItemView else { return false }
        coordinator?.commitDrag()
        return true
    }

    /// Gently scrolls horizontally when the pointer nears the left or right edge
    /// of the scroll clip view during a drag.
    private func autoScrollIfNearEdges(_ sender: NSDraggingInfo) {
        guard let clipView = enclosingScrollView?.contentView else { return }
        let inClip = clipView.convert(sender.draggingLocation, from: nil)
        let edgeZone: CGFloat = 26
        let step: CGFloat = 12
        var origin = clipView.bounds.origin
        if inClip.x < clipView.bounds.minX + edgeZone {
            origin.x -= step
        } else if inClip.x > clipView.bounds.maxX - edgeZone {
            origin.x += step
        } else {
            return
        }
        let minX = frame.minX
        let maxX = max(minX, frame.maxX - clipView.bounds.width)
        origin.x = min(max(origin.x, minX), maxX)
        clipView.scroll(to: origin)
        enclosingScrollView?.reflectScrolledClipView(clipView)
    }
}

// MARK: - LayoutBarContainer (Live Animated Reordering)

final class MenuBarLayoutBarContainer: NSView {
    enum DraggingPhase {
        case entered, exited, updated, ended
    }

    private lazy var widthConstraint: NSLayoutConstraint = {
        let constraint = widthAnchor.constraint(equalToConstant: 0)
        constraint.isActive = true
        return constraint
    }()

    private lazy var heightConstraint: NSLayoutConstraint = {
        let constraint = heightAnchor.constraint(equalToConstant: 0)
        constraint.isActive = true
        return constraint
    }()

    let section: MenuBarOrganizerSection
    private weak var coordinator: MenuBarLayoutBarCoordinator?
    private var backdrop: MenuBarOrganizerBackdrop
    private var strings: MenuBarOrganizerStrings

    var shouldAnimateNextLayoutPass = true
    private var isAnimatingLayout = false
    private var animationToken = 0

    var arrangedViews: [MenuBarLayoutBarItemView] = [] {
        didSet {
            layoutArrangedViews(oldViews: oldValue)
        }
    }

    init(section: MenuBarOrganizerSection,
         coordinator: MenuBarLayoutBarCoordinator,
         backdrop: MenuBarOrganizerBackdrop,
         strings: MenuBarOrganizerStrings) {
        self.section = section
        self.coordinator = coordinator
        self.backdrop = backdrop
        self.strings = strings
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        unregisterDraggedTypes()
        coordinator.register(self, for: section)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(tiles: [MenuBarLayoutTileDescriptor],
                backdrop: MenuBarOrganizerBackdrop,
                strings: MenuBarOrganizerStrings) {
        self.backdrop = backdrop
        self.strings = strings

        // Never overwrite arrangedViews while a drag session is active (matches Ice's canSetArrangedViews).
        guard coordinator?.isDragging != true else { return }

        let existingByID = Dictionary(arrangedViews.map { ($0.descriptor.id, $0) },
                                      uniquingKeysWith: { first, _ in first })
        var rebuilt: [MenuBarLayoutBarItemView] = []
        rebuilt.reserveCapacity(tiles.count)
        let movableCount = tiles.filter { !$0.isPinned }.count

        for (idx, tile) in tiles.enumerated() {
            if let existing = existingByID[tile.id] {
                existing.configure(descriptor: tile, section: section, index: idx,
                                   movableCount: movableCount, backdrop: backdrop, strings: strings)
                rebuilt.append(existing)
            } else {
                let view = MenuBarLayoutBarItemView(
                    descriptor: tile,
                    section: section,
                    index: idx,
                    movableCount: movableCount,
                    backdrop: backdrop,
                    strings: strings,
                    coordinator: coordinator
                )
                rebuilt.append(view)
            }
        }

        let orderChanged = rebuilt.map(\.descriptor.id) != arrangedViews.map(\.descriptor.id)
        if orderChanged {
            shouldAnimateNextLayoutPass = false
            arrangedViews = rebuilt
        } else {
            shouldAnimateNextLayoutPass = false
            layoutArrangedViews(oldViews: arrangedViews)
        }
    }

    private func layoutArrangedViews(oldViews: [MenuBarLayoutBarItemView]? = nil) {
        let animate = shouldAnimateNextLayoutPass
        shouldAnimateNextLayoutPass = true

        let oldViews = oldViews ?? arrangedViews
        for view in oldViews where !arrangedViews.contains(view) {
            view.removeFromSuperview()
            view.hasContainer = false
        }

        let maxHeight = arrangedViews.lazy.map { $0.bounds.height }.max() ?? 32
        var cursorX: CGFloat = 0

        if animate {
            animationToken += 1
            let token = animationToken
            isAnimatingLayout = true
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                context.allowsImplicitAnimation = true
                cursorX = self.positionArrangedViews(maxHeight: maxHeight, animateExisting: true)
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    if self?.animationToken == token {
                        self?.isAnimatingLayout = false
                    }
                }
            })
        } else {
            cursorX = positionArrangedViews(maxHeight: maxHeight, animateExisting: false)
        }

        widthConstraint.constant = cursorX
        heightConstraint.constant = maxHeight
    }

    private func positionArrangedViews(maxHeight: CGFloat, animateExisting: Bool) -> CGFloat {
        var cursorX: CGFloat = 0
        for view in arrangedViews {
            let gap: CGFloat = (cursorX > 0 && needsSeparation(view)) ? 2 : 0
            cursorX += gap
            let origin = CGPoint(x: cursorX, y: ((maxHeight - view.bounds.height) / 2).rounded())
            if subviews.contains(view) {
                if animateExisting {
                    view.animator().setFrameOrigin(origin)
                } else {
                    view.setFrameOrigin(origin)
                }
            } else {
                addSubview(view)
                view.hasContainer = true
                view.setFrameOrigin(origin)
            }
            cursorX += view.bounds.width
        }
        return cursorX
    }

    /// Captured macOS status-item windows already include native horizontal padding,
    /// so we use Ice's spacing = 0 for them while adding 2pt breathing room around
    /// fallback app icons and Tina's pinned icon.
    private func needsSeparation(_ view: MenuBarLayoutBarItemView) -> Bool {
        view.descriptor.isPinned || view.descriptor.preview?.isMenuBarCapture != true
    }

    @discardableResult
    func updateArrangedViewsForDrag(with draggingInfo: NSDraggingInfo, phase: DraggingPhase) -> NSDragOperation {
        guard let sourceView = draggingInfo.draggingSource as? MenuBarLayoutBarItemView else {
            return []
        }

        switch phase {
        case .entered:
            if !arrangedViews.contains(sourceView) {
                shouldAnimateNextLayoutPass = false
            }
            return updateArrangedViewsForDrag(with: draggingInfo, phase: .updated)

        case .exited:
            if let sourceIndex = arrangedViews.firstIndex(of: sourceView) {
                shouldAnimateNextLayoutPass = false
                arrangedViews.remove(at: sourceIndex)
            }
            return .move

        case .updated:
            if sourceView.oldContainerInfo == nil,
               let sourceIndex = arrangedViews.firstIndex(of: sourceView) {
                sourceView.oldContainerInfo = (self, sourceIndex)
            }

            let enabledViews = arrangedViews.filter(\.isEnabled)
            if enabledViews.isEmpty {
                if !arrangedViews.contains(sourceView) {
                    arrangedViews.insert(sourceView, at: 0)
                }
                return .move
            }

            let draggingLocation = convert(draggingInfo.draggingLocation, from: nil)
            guard !isAnimatingLayout,
                  let destinationView = nearestEnabledView(to: draggingLocation.x, in: enabledViews),
                  destinationView !== sourceView,
                  destinationView.layer?.animationKeys()?.isEmpty != false,
                  let destinationIndex = arrangedViews.firstIndex(of: destinationView) else {
                return .move
            }

            if let sourceIndex = arrangedViews.firstIndex(of: sourceView) {
                // Within the same container, require pointer within the destination view's
                // horizontal span (Ice's anti-jitter rule) before swapping.
                let midX = destinationView.frame.midX
                let halfW = destinationView.frame.width / 2
                guard ((midX - halfW)...(midX + halfW)).contains(draggingLocation.x) else {
                    return .move
                }
                let targetOffset = destinationIndex > sourceIndex ? destinationIndex + 1 : destinationIndex
                arrangedViews.move(fromOffsets: IndexSet(integer: sourceIndex), toOffset: targetOffset)
            } else {
                // Entering from another section: insert left or right of the nearest enabled item,
                // keeping any pinned trailing items (like Tina) anchored at the far right.
                let insertIndex = draggingLocation.x > destinationView.frame.midX
                    ? destinationIndex + 1
                    : destinationIndex
                let maxMovableInsert = arrangedViews.firstIndex(where: { $0.descriptor.isPinned }) ?? arrangedViews.count
                arrangedViews.insert(sourceView, at: min(insertIndex, maxMovableInsert))
            }
            return .move

        case .ended:
            return .move
        }
    }

    private func nearestEnabledView(to xPosition: CGFloat,
                                    in candidates: [MenuBarLayoutBarItemView]) -> MenuBarLayoutBarItemView? {
        candidates.min { a, b in
            abs(a.frame.midX - xPosition) < abs(b.frame.midX - xPosition)
        }
    }
}

// MARK: - LayoutBarItemView (Icon Tile + Drag Source + Hover Tooltip + Context Menu)

final class MenuBarLayoutBarItemView: NSView {
    private(set) var descriptor: MenuBarLayoutTileDescriptor
    private var section: MenuBarOrganizerSection
    private var indexInSection: Int
    private var movableCountInSection: Int
    private var backdrop: MenuBarOrganizerBackdrop
    private var strings: MenuBarOrganizerStrings
    private weak var coordinator: MenuBarLayoutBarCoordinator?

    var oldContainerInfo: (container: MenuBarLayoutBarContainer, index: Int)?
    var hasContainer = false

    var isEnabled: Bool { !descriptor.isPinned }

    var isDraggingPlaceholder = false {
        didSet {
            if oldValue != isDraggingPlaceholder { needsDisplay = true }
        }
    }

    private var isHovered = false {
        didSet {
            if oldValue != isHovered { needsDisplay = true }
        }
    }

    private var hoverTrackingArea: NSTrackingArea?

    init(descriptor: MenuBarLayoutTileDescriptor,
         section: MenuBarOrganizerSection,
         index: Int,
         movableCount: Int,
         backdrop: MenuBarOrganizerBackdrop,
         strings: MenuBarOrganizerStrings,
         coordinator: MenuBarLayoutBarCoordinator?) {
        self.descriptor = descriptor
        self.section = section
        self.indexInSection = index
        self.movableCountInSection = movableCount
        self.backdrop = backdrop
        self.strings = strings
        self.coordinator = coordinator

        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        unregisterDraggedTypes()
        applyDescriptor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(descriptor: MenuBarLayoutTileDescriptor,
                   section: MenuBarOrganizerSection,
                   index: Int,
                   movableCount: Int,
                   backdrop: MenuBarOrganizerBackdrop,
                   strings: MenuBarOrganizerStrings) {
        let changed = self.descriptor != descriptor
            || self.backdrop != backdrop
            || self.section != section
            || self.indexInSection != index
            || self.movableCountInSection != movableCount
        self.descriptor = descriptor
        self.section = section
        self.indexInSection = index
        self.movableCountInSection = movableCount
        self.backdrop = backdrop
        self.strings = strings
        if changed {
            applyDescriptor()
        }
    }

    private func applyDescriptor() {
        setFrameSize(computedSize())
        toolTip = descriptor.tooltipSummary
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(descriptor.tooltipSummary)
        needsDisplay = true
    }

    private func computedSize() -> CGSize {
        if descriptor.isPinned {
            return CGSize(width: 30, height: 32)
        }
        if let preview = descriptor.preview, preview.isMenuBarCapture {
            let size = preview.displaySize(maxHeight: 40, maxWidth: 180)
            return CGSize(width: max(22, size.width), height: max(26, size.height))
        }
        return CGSize(width: 30, height: 32)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            isHovered = false
            coordinator?.tooltip.hide(ifOwnedBy: self)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        guard coordinator?.isDragging != true else { return }
        isHovered = true
        coordinator?.tooltip.show(
            title: descriptor.displayName,
            status: descriptor.statusText,
            isPinned: descriptor.isPinned,
            near: self
        )
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if isHovered {
            isHovered = false
            coordinator?.tooltip.hide(ifOwnedBy: self)
        }
    }

    override func mouseDown(with event: NSEvent) {
        coordinator?.tooltip.hide()
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isEnabled else { return }
        isHovered = false
        coordinator?.beginDrag()

        if let container = superview as? MenuBarLayoutBarContainer,
           let idx = container.arrangedViews.firstIndex(of: self) {
            oldContainerInfo = (container, idx)
        }

        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setData(Data(), forType: .tinaMenuBarLayoutItem)

        let dragImage = renderDragImage()
        let dragSize = dragImage.size
        let dragFrame = NSRect(
            x: (bounds.width - dragSize.width) / 2,
            y: (bounds.height - dragSize.height) / 2,
            width: dragSize.width,
            height: dragSize.height
        )

        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(dragFrame, contents: dragImage)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEnabled else { return nil }
        coordinator?.tooltip.hide()
        let menu = NSMenu()
        for destination in MenuBarOrganizerSection.allCases where destination != section {
            let item = NSMenuItem(
                title: "\(strings.layoutMoveToPrefix) \(sectionTitle(destination))",
                action: #selector(contextMoveToSection(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = destination.rawValue
            menu.addItem(item)
        }
        menu.addItem(.separator())

        let leftItem = NSMenuItem(title: strings.layoutMoveLeft, action: #selector(contextMoveLeft), keyEquivalent: "")
        leftItem.target = self
        leftItem.isEnabled = indexInSection > 0
        menu.addItem(leftItem)

        let rightItem = NSMenuItem(title: strings.layoutMoveRight, action: #selector(contextMoveRight), keyEquivalent: "")
        rightItem.target = self
        rightItem.isEnabled = indexInSection < movableCountInSection - 1
        menu.addItem(rightItem)

        if !descriptor.isLive {
            menu.addItem(.separator())
            let removeItem = NSMenuItem(title: strings.layoutRemoveOffline, action: #selector(contextRemoveOffline), keyEquivalent: "")
            removeItem.target = self
            menu.addItem(removeItem)
        }
        return menu
    }

    @objc private func contextMoveToSection(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let destination = MenuBarOrganizerSection(rawValue: raw) else { return }
        coordinator?.onMoveToSection?(descriptor.id, destination)
    }

    @objc private func contextMoveLeft() {
        coordinator?.onShiftItem?(descriptor.id, -1)
    }

    @objc private func contextMoveRight() {
        coordinator?.onShiftItem?(descriptor.id, 1)
    }

    @objc private func contextRemoveOffline() {
        coordinator?.onRemoveOffline?(descriptor.id)
    }

    private func sectionTitle(_ sec: MenuBarOrganizerSection) -> String {
        switch sec {
        case .visible: return strings.layoutVisibleSection
        case .hidden: return strings.layoutHiddenSection
        case .alwaysHidden: return strings.layoutAlwaysHiddenSection
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let fg: NSColor = backdrop.isDark ? .white : .black

        if isDraggingPlaceholder {
            let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 6, yRadius: 6)
            fg.withAlphaComponent(0.12).setFill()
            path.fill()
            fg.withAlphaComponent(0.55).setStroke()
            path.lineWidth = 1.25
            path.setLineDash([4, 2], count: 2, phase: 0)
            path.stroke()
            return
        }

        if descriptor.isPinned {
            let bgPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
            fg.withAlphaComponent(isHovered ? 0.22 : 0.11).setFill()
            bgPath.fill()
            fg.withAlphaComponent(0.24).setStroke()
            bgPath.lineWidth = 1
            bgPath.stroke()
            drawPinnedTinaGlyph(foreground: fg, in: bounds)
            return
        }

        if isHovered {
            let hoverPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
            fg.withAlphaComponent(0.18).setFill()
            hoverPath.fill()
        }

        if !descriptor.isLive {
            let dashed = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 6, yRadius: 6)
            fg.withAlphaComponent(0.32).setStroke()
            dashed.lineWidth = 1
            dashed.setLineDash([3, 2], count: 2, phase: 0)
            dashed.stroke()
        }

        let alpha: CGFloat = descriptor.isLive ? 1.0 : 0.52
        drawIconContent(foreground: fg, alpha: alpha, in: bounds)
    }

    private func drawIconContent(foreground: NSColor, alpha: CGFloat, in rect: NSRect) {
        NSGraphicsContext.current?.imageInterpolation = .high
        if let preview = descriptor.preview {
            let targetSize = preview.displaySize(maxHeight: 40, maxWidth: 180)
            let drawRect = NSRect(
                x: rect.midX - targetSize.width / 2,
                y: rect.midY - targetSize.height / 2,
                width: targetSize.width,
                height: targetSize.height
            ).integral
            preview.image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: alpha)
        } else if let symbol = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) {
            let tinted = tintedTemplateImage(symbol, color: foreground.withAlphaComponent(0.80 * alpha),
                                             pointSize: 16, weight: .regular)
            let size = CGSize(width: 20, height: 20)
            let drawRect = NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                  width: size.width, height: size.height).integral
            tinted.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
    }

    private func drawPinnedTinaGlyph(foreground: NSColor, in rect: NSRect) {
        let glyphSize: CGFloat = 18
        let glyphRect = NSRect(x: rect.midX - glyphSize / 2, y: rect.midY - glyphSize / 2,
                               width: glyphSize, height: glyphSize).integral
        if let mark = BlackHoleGlyph.mark(symbolName: "") {
            let tinted = tintedImage(mark, color: foreground, size: NSSize(width: glyphSize, height: glyphSize))
            tinted.draw(in: glyphRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else if let fallback = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil) {
            let tinted = tintedTemplateImage(fallback, color: foreground, pointSize: 13, weight: .regular)
            tinted.draw(in: glyphRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }

        if let lock = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil) {
            let lockImage = tintedTemplateImage(lock, color: foreground.withAlphaComponent(0.82),
                                                pointSize: 7.5, weight: .bold)
            let lockSize = lockImage.size
            let lockRect = NSRect(
                x: rect.maxX - lockSize.width - 2.5,
                y: rect.minY + 2.5,
                width: lockSize.width,
                height: lockSize.height
            )
            lockImage.draw(in: lockRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
    }

    /// Renders a high-contrast pill drag image using the live menu bar backdrop color
    /// so white menu bar glyphs remain clearly visible while dragged over light chrome.
    private func renderDragImage() -> NSImage {
        let padX: CGFloat = 6
        let padY: CGFloat = 4
        let size = NSSize(width: bounds.width + padX * 2, height: bounds.height + padY * 2)
        let fg: NSColor = backdrop.isDark ? .white : .black
        let bg = NSColor(srgbRed: backdrop.red, green: backdrop.green, blue: backdrop.blue, alpha: 0.96)

        return NSImage(size: size, flipped: false) { rect in
            let pill = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            bg.setFill()
            pill.fill()
            NSColor.controlAccentColor.withAlphaComponent(0.85).setStroke()
            pill.lineWidth = 1.5
            pill.stroke()
            let inner = NSRect(x: padX, y: padY, width: self.bounds.width, height: self.bounds.height)
            self.drawIconContent(foreground: fg, alpha: self.descriptor.isLive ? 1.0 : 0.65, in: inner)
            return true
        }
    }

    private func tintedTemplateImage(_ image: NSImage, color: NSColor,
                                     pointSize: CGFloat, weight: NSFont.Weight) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        let configured = image.withSymbolConfiguration(config) ?? image
        return tintedImage(configured, color: color, size: configured.size)
    }

    private func tintedImage(_ image: NSImage, color: NSColor, size: NSSize) -> NSImage {
        let targetSize = (size.width > 0 && size.height > 0) ? size : NSSize(width: 18, height: 18)
        return NSImage(size: targetSize, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

extension MenuBarLayoutBarItemView: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .move
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        session.animatesToStartingPositionsOnCancelOrFail = false
        DispatchQueue.main.async {
            self.isDraggingPlaceholder = true
        }
    }

    func draggingSession(_ session: NSDraggingSession,
                         endedAt screenPoint: NSPoint,
                         operation: NSDragOperation) {
        defer { oldContainerInfo = nil }
        isDraggingPlaceholder = false

        if operation == [] || !hasContainer {
            coordinator?.cancelDrag(source: self)
        } else {
            coordinator?.targetedSection = nil
            coordinator?.isDragging = false
        }
    }
}

extension MenuBarLayoutBarItemView: NSAccessibilityLayoutItem {}

// MARK: - Instant Floating Hover Tooltip Panel

/// Lightweight non-activating tooltip popover that shows an item's display name
/// and optional status pill immediately on hover, without clipping inside the
/// horizontal scroll view or delaying like AppKit's default 1-second tooltip.
@MainActor
final class MenuBarLayoutTooltipPanel {
    private var panel: NSPanel?
    private weak var currentOwner: NSView?

    func show(title: String, status: String?, isPinned: Bool, near owner: NSView) {
        guard let ownerWindow = owner.window, ownerWindow.isVisible else { return }
        currentOwner = owner
        let panel = ensurePanel()

        let content = TooltipPillView(title: title, status: status, isPinned: isPinned)
        let hosting = NSHostingView(rootView: content)
        let fitting = hosting.fittingSize
        let size = NSSize(width: ceil(fitting.width), height: ceil(fitting.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting

        let ownerRectInWindow = owner.convert(owner.bounds, to: nil)
        let ownerScreenFrame = ownerWindow.convertToScreen(ownerRectInWindow)
        let visibleScreen = ownerWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let gap: CGFloat = 6

        var origin = NSPoint(
            x: ownerScreenFrame.midX - size.width / 2,
            y: ownerScreenFrame.minY - gap - size.height
        )
        if visibleScreen != .zero {
            if origin.y < visibleScreen.minY + 4 {
                origin.y = ownerScreenFrame.maxY + gap
            }
            origin.x = min(max(visibleScreen.minX + 4, origin.x), visibleScreen.maxX - size.width - 4)
            origin.y = min(max(visibleScreen.minY + 4, origin.y), visibleScreen.maxY - size.height - 4)
        }

        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFront(nil)
    }

    func hide(ifOwnedBy owner: NSView) {
        guard currentOwner === owner else { return }
        hide()
    }

    func hide() {
        currentOwner = nil
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.panel = panel
        return panel
    }

    private struct TooltipPillView: View {
        let title: String
        let status: String?
        let isPinned: Bool

        var body: some View {
            HStack(spacing: 5) {
                if isPinned {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let status, !status.isEmpty {
                    Text(status)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.secondary.opacity(0.18)))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75))
            .fixedSize()
        }
    }
}
