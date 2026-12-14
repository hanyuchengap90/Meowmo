import AppKit
import SwiftUI
import UniformTypeIdentifiers

// 说明：全项目不使用 @State / @StateObject / @Binding 等属性包装或宏，
// 界面状态统一放在 ObservableObject 里，保证只装「命令行工具」也能编译。

struct ProgressBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.accent.opacity(0.18))
                Capsule()
                    .fill(LinearGradient(gradient: Gradient(colors: [Theme.accentLight, Theme.accent]),
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: value > 0 ? max(g.size.width * CGFloat(value), 6) : 0)
            }
        }
        .frame(height: 6)
    }
}

struct CountPill: View {
    let n: Int
    var body: some View {
        Text(n > 0 ? "\(n) 待办" : "全部完成")
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(Theme.accent))
    }
}

struct CheckCircle: View {
    let done: Bool
    var body: some View {
        ZStack {
            Circle().strokeBorder(done ? Theme.accent : Theme.muted.opacity(0.7), lineWidth: 1.6)
            Circle().fill(Theme.accent)
                .scaleEffect(done ? 1 : 0.01)
                .opacity(done ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .heavy))
                .foregroundColor(.white)
                .scaleEffect(done ? 1 : 0.3)
                .opacity(done ? 1 : 0)
        }
        .frame(width: 18, height: 18)
    }
}

struct TextButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.deep)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct DueLabel: View {
    let due: Date
    let done: Bool
    var body: some View {
        let overdue = !done && due <= Date()
        HStack(spacing: 3) {
            Image(systemName: overdue ? "alarm.fill" : "alarm")
            Text(Fmt.due(due))
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundColor(done ? Theme.muted : (overdue ? Theme.overdue : Theme.deep))
    }
}

struct CatBadge: View {
    let size: CGFloat
    var body: some View {
        Image(nsImage: CatIcon.image(alert: true, size: size))
            .frame(width: size, height: size)
    }
}

/// 提醒时间选择：上面一排快捷选项（点一下就设好），下面自定义时间 + ✓
struct DuePickerRow: View {
    let draft: Date
    let hasExisting: Bool
    let onDraft: (Date) -> Void
    let onPick: (Date) -> Void          // 快捷选项：直接生效
    let onConfirm: () -> Void
    let onCancel: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Fmt.presets()) { p in
                    Button(action: { onPick(p.date) }) {
                        Text(p.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.deep)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Theme.accent.opacity(0.18)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PlainButtonStyle())
                    .help(Fmt.due(p.date))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text("自定义").font(.system(size: 11)).foregroundColor(Theme.muted)
                DatePicker("", selection: Binding(get: { draft }, set: { onDraft($0) }),
                           displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(CompactDatePickerStyle())
                    .fixedSize()
                Button(action: onConfirm) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.accent))
                        .contentShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .help("确定")
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.muted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.accent.opacity(0.15)))
                        .contentShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
                .help("取消")
                Spacer(minLength: 0)
            }
            if hasExisting {
                Button(action: onRemove) {
                    Text("移除提醒").font(.system(size: 11)).foregroundColor(Theme.overdue)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent.opacity(0.10)))
    }
}

/// 勾选圆圈：点击区域放大到 28pt，并用高优先级手势立即响应
struct CheckButton: View {
    let done: Bool
    let action: () -> Void
    var body: some View {
        CheckCircle(done: done)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
            .highPriorityGesture(TapGesture().onEnded { action() })
            .help(done ? "标记为未完成" : "标记为完成")
    }
}

/// 单行输入框（AppKit 包装）：可自动获得焦点，回车 / Esc / 失焦都有回调
struct InlineField: NSViewRepresentable {
    let text: String
    var placeholder: String = ""
    var fontSize: CGFloat = 13
    var bold = false
    var color: NSColor = Theme.nsInk
    var autoFocus = false
    var clearOnCommit = false            // 回车后立刻清空（用于「添加待办」输入框，防止重复提交）
    let onChange: (String) -> Void
    var onCommit: () -> Void = {}
    var onEnd: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let tf = NSTextField(string: text)
        tf.isBordered = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.placeholderString = placeholder
        tf.font = bold ? .boldSystemFont(ofSize: fontSize) : .systemFont(ofSize: fontSize)
        tf.textColor = color
        tf.lineBreakMode = .byTruncatingTail
        tf.cell?.usesSingleLineMode = true
        tf.cell?.wraps = false
        tf.cell?.isScrollable = true
        tf.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tf.delegate = context.coordinator
        if autoFocus {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                tf.window?.makeFirstResponder(tf)
            }
        }
        return tf
    }

    func updateNSView(_ tf: NSTextField, context: Context) {
        context.coordinator.parent = self
        if tf.currentEditor() == nil && tf.stringValue != text { tf.stringValue = text }
        tf.textColor = color
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: InlineField
        init(_ p: InlineField) { parent = p }

        func controlTextDidChange(_ obj: Notification) {
            if let tf = obj.object as? NSTextField { parent.onChange(tf.stringValue) }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            if sel == #selector(NSResponder.insertNewline(_:)) {
                parent.onCommit()
                if parent.clearOnCommit {
                    textView.string = ""
                    (control as? NSTextField)?.stringValue = ""
                    parent.onChange("")
                }
                return true
            }
            if sel == #selector(NSResponder.cancelOperation(_:)) {
                control.window?.makeFirstResponder(nil)
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) { parent.onEnd() }
    }
}

/// 右下角拉伸把手
struct ResizeGrip: View {
    let mover: PanelMover
    var body: some View {
        Path { p in
            for i in 0..<3 {
                let o = CGFloat(i) * 4
                p.move(to: CGPoint(x: 12, y: 3 + o))
                p.addLine(to: CGPoint(x: 3 + o, y: 12))
            }
        }
        .stroke(Theme.muted.opacity(0.7), lineWidth: 1.2)
        .frame(width: 14, height: 14)
        .padding(6)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1)
                    .onChanged { _ in mover.resize() }
                    .onEnded { _ in mover.end(resized: true) })
        .help("拖动调整大小")
    }
}

// MARK: - 拖放

enum DragDrop {
    static let types: [UTType] = [.plainText, .utf8PlainText]

    static func provider(_ id: UUID) -> NSItemProvider {
        NSItemProvider(object: id.uuidString as NSString)
    }

    /// 把拖进来的待办移动到 group 中 before 之前
    static func handle(_ providers: [NSItemProvider], store: Store, group: UUID, before: UUID?) -> Bool {
        guard let p = providers.first else { return false }
        _ = p.loadObject(ofClass: NSString.self) { obj, _ in
            guard let ns = obj as? NSString, let id = UUID(uuidString: ns as String) else { return }
            DispatchQueue.main.async {
                withAnimation(Theme.soft) { store.move(item: id, toGroup: group, before: before) }
            }
        }
        return true
    }

    /// isTargeted 绑定：把「当前悬停的投放目标」记在 model 里
    static func target(_ key: String, get: @escaping () -> String?, set: @escaping (String?) -> Void) -> Binding<Bool> {
        Binding(get: { get() == key },
                set: { on in
                    if on { set(key) } else if get() == key { set(nil) }
                })
    }
}

struct DropLine: View {
    let show: Bool
    var body: some View {
        Capsule().fill(Theme.accent)
            .frame(height: 2)
            .opacity(show ? 1 : 0)
    }
}
