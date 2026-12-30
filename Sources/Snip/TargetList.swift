import AppKit
import SnipCore

final class TargetList: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private static let lastTargetKey = "lastTarget"

    private let table = NSTableView()
    private var targets: [Target] = []
    private var visible: [Target] = []

    var onChange: () -> Void = {}

    var query = "" {
        didSet { filter() }
    }

    var selected: Target? {
        visible.indices.contains(table.selectedRow) ? visible[table.selectedRow] : nil
    }

    init() {
        super.init(frame: .zero)

        let column = NSTableColumn(identifier: .init("target"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 42
        table.style = .inset
        table.backgroundColor = .clear
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ targets: [Target]) {
        self.targets = targets
        filter()

        let last = UserDefaults.standard.string(forKey: Self.lastTargetKey)
        select(row: visible.firstIndex { $0.sessionId == last } ?? 0)
    }

    func move(by offset: Int) {
        guard !visible.isEmpty else { return }

        select(row: min(max(table.selectedRow + offset, 0), visible.count - 1))
    }

    func rememberSelection() {
        UserDefaults.standard.set(selected?.sessionId, forKey: Self.lastTargetKey)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        visible.count
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let target = visible[row]

        let dot = NSTextField(labelWithString: "●")
        dot.font = .systemFont(ofSize: 9)
        dot.textColor = target.isBusy ? .systemOrange : target.isRunning ? .systemGreen : .tertiaryLabelColor
        dot.toolTip = target.isBusy ? "Working" : target.isRunning ? "Ready" : "Closed: Snip opens it first"

        let title = NSTextField(labelWithString: target.title)
        title.font = Typeface.rounded(13, .semibold)
        title.lineBreakMode = .byTruncatingTail

        let place = [target.worktree, target.branch].compactMap { $0 }.joined(separator: " · ")
        let detail = NSTextField(labelWithString: place)
        detail.font = Typeface.rounded(11)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingMiddle

        let words = NSStackView(views: [title, detail])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = 1

        [title, detail].forEach {
            $0.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let stack = NSStackView(views: [dot, words])
        stack.spacing = 8
        stack.toolTip = "\(target.title)\n\(place)"

        return stack
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        Motion.crossfade(self)
        onChange()
    }

    private func filter() {
        let current = selected?.sessionId
        visible = targets.filter { $0.matches(query) }
        Motion.crossfade(self)
        table.reloadData()
        select(row: visible.firstIndex { $0.sessionId == current } ?? 0)
    }

    private func select(row: Int) {
        guard visible.indices.contains(row) else { return onChange() }

        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
        onChange()
    }
}
