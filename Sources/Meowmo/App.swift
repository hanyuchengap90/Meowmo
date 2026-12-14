// Meowmo · 喵备忘
// 一只住在菜单栏里的小猫，帮你记待办、到点提醒你。
//
// 单击小猫：打开 / 关闭浮窗（所有操作都在浮窗里）
// 右键小猫：菜单

import AppKit
import SwiftUI
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var panel: PreviewPanel!
    var panelShown = false
    var outsideMonitor: Any?
    var alerting = false            // 有提醒还没看
    var lastPinned = false

    let store = Store.shared
    let ui = PanelUI()
    let mover = PanelMover()

    // 浮窗位置 / 大小记忆
    let defaults = UserDefaults.standard
    static let defaultSize = NSSize(width: 340, height: 500)
    var detached: Bool {                       // 用户拖动过 → 不再贴着小猫
        get { defaults.bool(forKey: "panelDetached") }
        set { defaults.set(newValue, forKey: "panelDetached") }
    }
    var savedFrame: NSRect? {
        get { defaults.string(forKey: "panelFrame").map { NSRectFromString($0) } }
        set { defaults.set(newValue.map { NSStringFromRect($0) }, forKey: "panelFrame") }
    }

    // MARK: 启动

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        setupStatusItem()
        setupPanel()

        lastPinned = store.pinned
        store.onChange = { [weak self] in
            DispatchQueue.main.async { self?.storeChanged() }
        }
        refreshStatus()

        Reminder.shared.onFire = { [weak self] notificationsOK in
            guard let self = self else { return }
            self.alerting = true
            self.refreshStatus()
            if !notificationsOK && !self.panelShown { self.showPanel() } // 没有通知权限时直接弹出浮窗
        }
        Reminder.shared.onOpen = { [weak self] in self?.showPanel() }
        Reminder.shared.start()

        if store.pinned { showPanel() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.removeEmptyItems()
        store.saveNow()
    }

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(handleClick(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.imagePosition = .imageLeading
            b.toolTip = "Meowmo · 单击打开，右键菜单"
        }
    }

    func setupPanel() {
        let size = savedFrame?.size ?? Self.defaultSize
        panel = PreviewPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true

        mover.panel = panel
        mover.onReset = { [weak self] in self?.resetPanel() }
        mover.onEnd = { [weak self] resized in
            guard let self = self else { return }
            if !resized { self.detached = true }
            self.savedFrame = self.panel.frame
        }

        let host = NSHostingView(rootView: PanelView(store: store, ui: ui, mover: mover))
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.onEscape = { [weak self] in self?.hidePanel(force: true) }
    }

    // MARK: 状态

    func storeChanged() {
        refreshStatus()
        if store.pinned != lastPinned {
            lastPinned = store.pinned
            applyPin()
        }
    }

    func refreshStatus() {
        guard let b = statusItem?.button else { return }
        b.image = CatIcon.image(alert: alerting)
        let n = store.undoneCount
        if n > 0 {
            b.attributedTitle = NSAttributedString(string: " \(n)", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: Theme.nsAccent,
            ])
        } else {
            b.title = ""
        }
    }

    func applyPin() {
        panel.level = store.pinned ? .floating : .popUpMenu
        if store.pinned {
            removeMonitor()
        } else if panelShown {
            installMonitor()
        }
    }

    // MARK: 点击：单击预览 / 双击编辑 / 右键菜单

    @objc func handleClick(_ sender: NSStatusBarButton) {
        guard let ev = NSApp.currentEvent else { return }
        if ev.type == .rightMouseUp || ev.modifierFlags.contains(.control) {
            showMenu()
            return
        }
        if ev.clickCount >= 2 { return }   // 双击 = 单击，不重复开关
        if panelShown { hidePanel(force: true) } else { showPanel() }
    }

    // MARK: 浮窗

    func showPanel() {
        if panelShown {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        guard let b = statusItem.button, let bw = b.window else { return }
        alerting = false
        refreshStatus()
        store.objectWillChange.send()          // 刷新「已过期」等时间相关显示

        var f = savedFrame ?? NSRect(origin: .zero, size: Self.defaultSize)
        let onScreen = NSScreen.screens.contains { $0.visibleFrame.intersects(f) }
        if !(detached && onScreen) {
            f = anchoredFrame(size: f.size, statusButton: b, in: bw)
        }
        panel.setFrame(f, display: true)
        panel.level = store.pinned ? .floating : .popUpMenu

        ui.resetTransient()
        ui.visible = false
        panelShown = true
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { self.ui.visible = true }
        }
        if !store.pinned { installMonitor() }
    }

    /// 贴在小猫正下方的位置
    func anchoredFrame(size: NSSize, statusButton b: NSStatusBarButton, in bw: NSWindow) -> NSRect {
        let anchor = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let vf = (bw.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let w = max(size.width, PanelMover.minSize.width)
        let h = min(max(size.height, PanelMover.minSize.height), vf.height - 8)
        var x = anchor.midX - w / 2
        x = min(max(x, vf.minX + 2), vf.maxX - w - 2)
        return NSRect(x: x, y: anchor.minY - h - 2, width: w, height: h)
    }

    /// 一键复原：回到小猫下方 + 默认大小
    func resetPanel() {
        detached = false
        savedFrame = nil
        guard let b = statusItem.button, let bw = b.window else { return }
        let f = anchoredFrame(size: Self.defaultSize, statusButton: b, in: bw)
        panel.setFrame(f, display: true, animate: true)
    }

    /// force=false 时，固定状态下不关闭（用于点击外部）
    func hidePanel(force: Bool) {
        guard panelShown else { return }
        if store.pinned && !force { return }
        panelShown = false
        removeMonitor()
        panel.makeFirstResponder(nil)          // 结束正在输入的内容
        withAnimation(.easeIn(duration: 0.12)) { ui.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            guard !self.panelShown else { return }
            self.panel.orderOut(nil)
            self.ui.resetTransient()
            self.store.removeEmptyItems()
        }
    }

    func installMonitor() {
        guard outsideMonitor == nil else { return }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hidePanel(force: false)
        }
    }

    func removeMonitor() {
        if let m = outsideMonitor { NSEvent.removeMonitor(m) }
        outsideMonitor = nil
    }

    // MARK: 右键菜单

    func showMenu() {
        hidePanel(force: true)
        let m = NSMenu()
        let pin = menuItem("固定浮窗", #selector(togglePin))
        pin.state = store.pinned ? .on : .off
        m.addItem(pin)
        m.addItem(.separator())
        m.addItem(menuItem("在 Finder 中显示数据文件", #selector(revealFile)))
        if #available(macOS 13.0, *) {
            let li = menuItem("开机自启", #selector(toggleLogin))
            li.state = SMAppService.mainApp.status == .enabled ? .on : .off
            m.addItem(li)
        }
        m.addItem(menuItem("通知设置…", #selector(openNotificationSettings)))
        m.addItem(.separator())
        m.addItem(menuItem("退出 Meowmo", #selector(quit)))
        statusItem.menu = m
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func menuItem(_ title: String, _ sel: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc func togglePin() {
        store.pinned.toggle()
        if store.pinned { showPanel() }
    }

    @objc func revealFile() {
        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
    }

    @objc func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func toggleLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let a = NSAlert()
            a.messageText = "设置开机自启失败"
            a.informativeText = "\(error.localizedDescription)\n可以在「系统设置 → 通用 → 登录项」里手动添加 Meowmo。"
            a.runModal()
        }
    }

    @objc func quit() {
        store.removeEmptyItems()
        store.saveNow()
        NSApp.terminate(nil)
    }

    // MARK: 主菜单（让 ⌘C / ⌘V / ⌘Z / ⌘A / ⌘Q 生效）

    func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        let q = NSMenuItem(title: "退出 Meowmo", action: #selector(quit), keyEquivalent: "q")
        q.target = self
        appMenu.addItem(q)
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        NSApp.mainMenu = main
    }
}

@main
struct MeowmoMain {
    static let delegate = AppDelegate()
    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)   // 不在 Dock 显示
        app.run()
    }
}
