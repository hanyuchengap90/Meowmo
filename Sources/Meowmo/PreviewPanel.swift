import AppKit
import SwiftUI

// 浮窗 = Meowmo 唯一的界面。所有操作都在这里：
//   勾选、快速添加、双击改名、悬停出现 ⏰ / ✕、拖动排序和换分组、
//   分组悬停出现 ＋ / ✎ / 🗑、右键菜单兜底。

/// 浮窗的界面状态（代替 @State）
final class PanelUI: ObservableObject {
    static let quickAddID = UUID()          // 「快速添加」的时间选择器

    @Published var visible = false
    @Published var hovered: UUID? = nil
    @Published var hoveredGroup: UUID? = nil
    @Published var dropTarget: String? = nil

    @Published var newItem = ""
    @Published var newDue: Date? = nil
    @Published var targetGroup: UUID? = nil

    @Published var editingItem: UUID? = nil     // 正在改名的待办
    @Published var editingGroup: UUID? = nil    // 正在改名的分组
    @Published var chainAdd = false             // 回车后是否在下面接着新建

    var lastSubmit: (String, Date)? = nil       // 防重复提交

    @Published var dueItem: UUID? = nil         // 正在设置提醒的待办
    @Published var dueDraft = Date()

    func resetTransient() {
        hovered = nil; hoveredGroup = nil; dropTarget = nil
        editingItem = nil; editingGroup = nil; chainAdd = false
        dueItem = nil
    }
}

/// 无边框浮窗：可以接收键盘输入，Esc 关闭
final class PreviewPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// 用鼠标的屏幕坐标拖动 / 拉伸浮窗
final class PanelMover {
    weak var panel: NSWindow?
    var onEnd: ((_ resized: Bool) -> Void)?
    var onReset: (() -> Void)?                  // 一键复原
    static let minSize = NSSize(width: 300, height: 320)

    private var startMouse: NSPoint?
    private var startFrame = NSRect.zero

    private func begin() -> (NSPoint, NSPoint)? {
        guard let p = panel else { return nil }
        let m = NSEvent.mouseLocation
        if startMouse == nil { startMouse = m; startFrame = p.frame }
        return (startMouse ?? m, m)
    }

    func move() {
        guard let (s, m) = begin(), let p = panel else { return }
        p.setFrameOrigin(NSPoint(x: startFrame.minX + m.x - s.x, y: startFrame.minY + m.y - s.y))
    }

    func resize() {
        guard let (s, m) = begin(), let p = panel else { return }
        let maxH = (p.screen ?? NSScreen.main)?.visibleFrame.height ?? 2000
        let w = max(Self.minSize.width, startFrame.width + (m.x - s.x))
        let h = min(max(Self.minSize.height, startFrame.height - (m.y - s.y)), maxH)
        p.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - h, width: w, height: h), display: true)
    }

    func end(resized: Bool) {
        guard startMouse != nil else { return }
        startMouse = nil
        onEnd?(resized)
    }
}

struct PanelView: View {
    @ObservedObject var store: Store
    @ObservedObject var ui: PanelUI
    let mover: PanelMover

    var body: some View {
        card
            .scaleEffect(ui.visible ? 1 : 0.94, anchor: .top)
            .opacity(ui.visible ? 1 : 0)
            .offset(y: ui.visible ? 0 : -8)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 16)
    }

    // MARK: 卡片

    var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(gradient: Gradient(colors: [Theme.accentLight, Theme.accent]),
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 5)

            VStack(alignment: .leading, spacing: 12) {
                header
                ProgressBar(value: store.progress)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(store.groups) { g in groupSection(g) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 4)
                    .padding(.trailing, 14)   // 给滚动条留位置，避免盖住 ⏰ / ✕
                }
                .frame(maxHeight: .infinity)
                .padding(.trailing, -8)       // 滚动条贴近卡片右边缘，内容区不被压窄太多
                quickAdd
                footer
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.28), lineWidth: 1))
        .overlay(ResizeGrip(mover: mover), alignment: .bottomTrailing)
        .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
    }

    // 标题栏：按住可拖动浮窗
    var header: some View {
        HStack(alignment: .center, spacing: 10) {
            CatBadge(size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text("Meowmo").font(.system(size: 16, weight: .bold)).foregroundColor(Theme.ink)
                Text(Fmt.today()).font(.system(size: 11)).foregroundColor(Theme.muted)
            }
            Spacer()
            CountPill(n: store.undoneCount)
            Button(action: { mover.onReset?() }) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Theme.accent.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(PlainButtonStyle())
            .help("一键复原：回到小猫下方，恢复默认大小")
            Button(action: { withAnimation(Theme.pop) { store.pinned.toggle() } }) {
                Image(systemName: store.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(store.pinned ? 0 : 45))
                    .foregroundColor(store.pinned ? .white : Theme.muted)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(store.pinned ? Theme.accent : Theme.accent.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(PlainButtonStyle())
            .help(store.pinned ? "已固定：点外面不会关闭。再点一次取消固定" : "固定浮窗：点外面不会关闭")
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 3)
                    .onChanged { _ in mover.move() }
                    .onEnded { _ in mover.end(resized: false) })
    }

    // MARK: 分组

    @ViewBuilder
    func groupSection(_ g: TodoGroup) -> some View {
        let key = "g:" + g.id.uuidString
        let hovered = ui.hoveredGroup == g.id
        let renaming = ui.editingGroup == g.id
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.deep)
                    .rotationEffect(.degrees(g.collapsed ? 0 : 90))
                if renaming {
                    InlineField(text: g.name, placeholder: "分组名称", fontSize: 12, bold: true, autoFocus: true,
                                onChange: { store.renameGroup(g.id, $0) },
                                onCommit: { finishGroupRename(g.id) },
                                onEnd: { finishGroupRename(g.id) })
                } else {
                    Text(g.name.isEmpty ? "未命名分组" : g.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.ink)
                }
                Text("\(g.items.filter { $0.done }.count)/\(g.items.count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Theme.muted)
                Spacer()
                if hovered && !renaming {
                    HStack(spacing: 2) {
                        miniButton("plus", help: "在这个分组添加待办") { addItem(to: g) }
                        miniButton("pencil", help: "重命名分组") { ui.editingGroup = g.id }
                        miniButton("trash", help: "删除分组") { confirmDeleteGroup(g) }
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.accent.opacity(ui.dropTarget == key ? 0.28 : 0.09)))
            .contentShape(Rectangle())
            .onTapGesture {
                if !renaming { withAnimation(Theme.soft) { store.toggleCollapse(g.id) } }
            }
            .onHover { inside in
                withAnimation(.easeOut(duration: 0.12)) {
                    if inside { ui.hoveredGroup = g.id } else if ui.hoveredGroup == g.id { ui.hoveredGroup = nil }
                }
            }
            .contextMenu {
                Button("添加待办") { addItem(to: g) }
                Button("重命名分组") { ui.editingGroup = g.id }
                Divider()
                Button("删除分组") { confirmDeleteGroup(g) }
            }
            .onDrop(of: DragDrop.types,
                    isTargeted: DragDrop.target(key, get: { ui.dropTarget }, set: { ui.dropTarget = $0 })) { ps in
                ui.dropTarget = nil
                return DragDrop.handle(ps, store: store, group: g.id, before: nil)
            }

            if !g.collapsed {
                if g.items.isEmpty {
                    Text("把待办拖到这里，或点分组上的 ＋")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.muted)
                        .padding(.horizontal, 30).padding(.vertical, 6)
                }
                ForEach(g.items) { item in
                    itemRow(item, in: g)
                        .transition(.asymmetric(
                            insertion: AnyTransition.move(edge: .top).combined(with: .opacity),
                            removal: AnyTransition.opacity.combined(with: .scale(scale: 0.95))))
                }
            }
        }
    }

    func miniButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Theme.deep)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.accent.opacity(0.15)))
                .contentShape(Circle())
        }
        .buttonStyle(PlainButtonStyle())
        .help(help)
    }

    // MARK: 待办

    func itemRow(_ item: TodoItem, in g: TodoGroup) -> some View {
        let key = "i:" + item.id.uuidString
        let hovered = ui.hovered == item.id
        let renaming = ui.editingItem == item.id
        let showTools = hovered && !renaming
        return VStack(alignment: .leading, spacing: 4) {
            DropLine(show: ui.dropTarget == key)
            HStack(alignment: .top, spacing: 6) {
                CheckButton(done: item.done) { withAnimation(Theme.pop) { store.toggle(item.id) } }
                    .padding(.top, -5)
                    .padding(.leading, -5)

                VStack(alignment: .leading, spacing: 3) {
                    if renaming {
                        InlineField(text: item.title, placeholder: "写点什么…", autoFocus: true,
                                    onChange: { store.setTitle(item.id, $0) },
                                    onCommit: { commitItem(item, in: g) },
                                    onEnd: { endItemEdit(item.id) })
                    } else {
                        Text(item.title.isEmpty ? "（未命名）" : item.title)
                            .font(.system(size: 13))
                            .strikethrough(item.done, color: Theme.muted)
                            .foregroundColor(item.done ? Theme.muted : Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .onTapGesture(count: 2) { ui.chainAdd = false; ui.editingItem = item.id }
                            .help("双击改名")
                    }
                    if let d = item.due, ui.dueItem != item.id {
                        Button(action: { openDue(item) }) { DueLabel(due: d, done: item.done) }
                            .buttonStyle(PlainButtonStyle())
                            .help("修改提醒")
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    miniButton("alarm", help: item.due == nil ? "设置提醒" : "修改提醒") { openDue(item) }
                    miniButton("xmark", help: "删除") {
                        withAnimation(Theme.soft) { ui.hovered = nil; store.deleteItem(item.id) }
                    }
                }
                .opacity(showTools ? 1 : 0)
                .allowsHitTesting(showTools)
            }
            .padding(.vertical, 5).padding(.leading, 8).padding(.trailing, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(hovered || renaming ? Theme.accent.opacity(0.13) : Color.clear))

            if ui.dueItem == item.id {
                DuePickerRow(draft: ui.dueDraft, hasExisting: item.due != nil,
                             onDraft: { ui.dueDraft = $0 }, onPick: pickDue,
                             onConfirm: confirmDue, onCancel: cancelDue, onRemove: removeDue)
                    .padding(.leading, 8)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) {
                if inside { ui.hovered = item.id } else if ui.hovered == item.id { ui.hovered = nil }
            }
        }
        .contextMenu {
            Button("重命名") { ui.chainAdd = false; ui.editingItem = item.id }
            Button(item.due == nil ? "设置提醒…" : "修改提醒…") { openDue(item) }
            if item.due != nil {
                Button("取消提醒") { store.setDue(item.id, nil) }
            }
            Divider()
            Button("删除") { withAnimation(Theme.soft) { store.deleteItem(item.id) } }
        }
        .onDrag { DragDrop.provider(item.id) }
        .onDrop(of: DragDrop.types,
                isTargeted: DragDrop.target(key, get: { ui.dropTarget }, set: { ui.dropTarget = $0 })) { ps in
            ui.dropTarget = nil
            return DragDrop.handle(ps, store: store, group: g.id, before: item.id)
        }
    }

    // MARK: 快速添加

    var targetGroupName: String {
        (store.group(ui.targetGroup) ?? store.groups.first)?.name ?? "待办"
    }

    var quickAdd: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Theme.accent))
                InlineField(text: ui.newItem, placeholder: "添加待办，回车确认", clearOnCommit: true,
                            onChange: { ui.newItem = $0 }, onCommit: submit)
                    .frame(maxWidth: .infinity)
                Button(action: openQuickDue) {
                    Image(systemName: ui.newDue == nil ? "alarm" : "alarm.fill")
                        .foregroundColor(ui.newDue == nil ? Theme.muted : Theme.accent)
                }
                .buttonStyle(PlainButtonStyle())
                .help("设置提醒时间")
                Menu {
                    ForEach(store.groups) { g in
                        Button(g.name.isEmpty ? "未命名分组" : g.name) { ui.targetGroup = g.id }
                    }
                } label: {
                    Text(targetGroupName)
                }
                .menuStyle(BorderlessButtonMenuStyle())
                .fixedSize()
                .help("添加到哪个分组")
            }
            if ui.dueItem == PanelUI.quickAddID {
                DuePickerRow(draft: ui.dueDraft, hasExisting: ui.newDue != nil,
                             onDraft: { ui.dueDraft = $0 }, onPick: pickDue,
                             onConfirm: confirmDue, onCancel: cancelDue, onRemove: removeDue)
                    .transition(.opacity)
            } else if let d = ui.newDue {
                HStack(spacing: 4) {
                    DueLabel(due: d, done: false)
                    Button(action: { withAnimation(Theme.soft) { ui.newDue = nil } }) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 10)).foregroundColor(Theme.muted)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.field))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1))
    }

    // MARK: 底栏

    var footer: some View {
        HStack(spacing: 14) {
            TextButton(title: "新分组", icon: "folder.badge.plus") {
                let id = withAnimation(Theme.soft) { store.addGroup() }
                ui.editingGroup = id
            }
            Spacer()
            TextButton(title: "清除已完成", icon: "sparkles") {
                withAnimation(Theme.soft) { store.clearDone() }
            }
            .opacity(store.doneCount > 0 ? 1 : 0.4)
        }
        .padding(.trailing, 14)   // 给拉伸把手留位置
    }

    // MARK: 动作

    /// 分组上的 ＋：新建一条空待办并直接进入输入
    func addItem(to g: TodoGroup) {
        let id = withAnimation(Theme.soft) { store.addItem("", to: g.id) }
        ui.chainAdd = true
        ui.editingItem = id
    }

    /// 回车：新建出来的待办会在下面接着新建一条；改名时直接结束
    func commitItem(_ item: TodoItem, in g: TodoGroup) {
        let title = store.allItems.first(where: { $0.id == item.id })?.title ?? ""
        if ui.chainAdd && !title.trimmingCharacters(in: .whitespaces).isEmpty {
            let id = withAnimation(Theme.soft) { store.addItem("", to: g.id, after: item.id) }
            ui.editingItem = id
        } else {
            ui.editingItem = nil
        }
    }

    /// 结束编辑：空的待办直接删掉
    func endItemEdit(_ id: UUID) {
        if let it = store.allItems.first(where: { $0.id == id }),
           it.title.trimmingCharacters(in: .whitespaces).isEmpty {
            withAnimation(Theme.soft) { store.deleteItem(id) }
        }
        if ui.editingItem == id { ui.editingItem = nil; ui.chainAdd = false }
    }

    func openDue(_ item: TodoItem) {
        withAnimation(Theme.soft) {
            ui.dueDraft = item.due ?? Fmt.defaultDue()
            ui.dueItem = item.id
        }
    }

    func openQuickDue() {
        withAnimation(Theme.soft) {
            if ui.dueItem == PanelUI.quickAddID {
                ui.dueItem = nil
            } else {
                ui.dueDraft = ui.newDue ?? Fmt.defaultDue()
                ui.dueItem = PanelUI.quickAddID
            }
        }
    }

    func confirmDue() {
        withAnimation(Theme.soft) {
            if ui.dueItem == PanelUI.quickAddID {
                ui.newDue = ui.dueDraft
            } else if let id = ui.dueItem {
                store.setDue(id, ui.dueDraft)
            }
            ui.dueItem = nil
        }
    }

    /// 快捷选项：点一下直接设好并收起
    func pickDue(_ date: Date) {
        ui.dueDraft = date
        confirmDue()
    }

    func cancelDue() {
        withAnimation(Theme.soft) { ui.dueItem = nil }
    }

    func removeDue() {
        withAnimation(Theme.soft) {
            if ui.dueItem == PanelUI.quickAddID {
                ui.newDue = nil
            } else if let id = ui.dueItem {
                store.setDue(id, nil)
            }
            ui.dueItem = nil
        }
    }

    func submit() {
        let s = ui.newItem.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        if let (last, at) = ui.lastSubmit, last == s, Date().timeIntervalSince(at) < 1 { return }
        ui.lastSubmit = (s, Date())
        withAnimation(Theme.soft) {
            store.addItem(s, to: ui.targetGroup, due: ui.newDue)
            ui.newDue = nil
            if ui.dueItem == PanelUI.quickAddID { ui.dueItem = nil }
        }
        ui.newItem = ""
    }

    func finishGroupRename(_ id: UUID) {
        if let g = store.group(id), g.name.trimmingCharacters(in: .whitespaces).isEmpty {
            store.renameGroup(id, "未命名分组")
        }
        if ui.editingGroup == id { ui.editingGroup = nil }
    }

    func confirmDeleteGroup(_ g: TodoGroup) {
        if !g.items.isEmpty {
            let a = NSAlert()
            a.messageText = "删除分组「\(g.name)」？"
            a.informativeText = "里面的 \(g.items.count) 条待办也会一起删除。"
            a.addButton(withTitle: "删除")
            a.addButton(withTitle: "取消")
            a.window.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1) // 盖在浮窗上面
            guard a.runModal() == .alertFirstButtonReturn else { return }
        }
        withAnimation(Theme.soft) { store.deleteGroup(g.id) }
    }
}
