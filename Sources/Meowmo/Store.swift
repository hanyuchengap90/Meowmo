import Foundation

// MARK: - 数据模型

struct TodoItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
    var due: Date? = nil          // 提醒时间（可选）
    var notified = false          // 是否已经提醒过
}

struct TodoGroup: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var collapsed = false
    var items: [TodoItem] = []
}

struct AppData: Codable {
    var version = 1
    var groups: [TodoGroup]
    var pinned: Bool
}

// MARK: - 存储
// 数据保存在 ~/Library/Application Support/Meowmo/data.json

final class Store: ObservableObject {
    static let shared = Store()

    @Published var groups: [TodoGroup] = [] { didSet { changed() } }
    @Published var pinned = false { didSet { changed() } }

    var onChange: (() -> Void)?

    let fileURL: URL
    private var loading = false
    private var saveWork: DispatchWorkItem?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Meowmo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("data.json")
        load()
    }

    // MARK: 读写

    private func load() {
        loading = true
        var needsSave = false
        if let d = try? Data(contentsOf: fileURL),
           let a = try? Self.decoder.decode(AppData.self, from: d) {
            groups = a.groups
            pinned = a.pinned
        } else if let migrated = Self.migrateFromStickyTodo() {
            groups = migrated
            needsSave = true
        } else {
            groups = [
                TodoGroup(name: "今天", items: [
                    TodoItem(title: "单击小猫：打开浮窗"),
                    TodoItem(title: "双击这条文字可以改名"),
                    TodoItem(title: "给待办设个提醒时间试试", due: Fmt.defaultDue()),
                ]),
                TodoGroup(name: "以后再说"),
            ]
            needsSave = true
        }
        loading = false
        if needsSave { saveNow() }
    }

    private func changed() {
        if !loading { scheduleSave() }
        onChange?()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        saveWork = nil
        let data = AppData(groups: groups, pinned: pinned)
        if let d = try? Self.encoder.encode(data) {
            try? d.write(to: fileURL, options: .atomic)
        }
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// 从旧版 StickyTodo 的 todo.md 导入（# 标题 → 分组，- [ ] → 待办）
    static func migrateFromStickyTodo() -> [TodoGroup]? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let old = base.appendingPathComponent("StickyTodo/todo.md")
        guard let text = try? String(contentsOf: old, encoding: .utf8) else { return nil }
        var result: [TodoGroup] = []
        for raw in text.components(separatedBy: "\n") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("#") {
                let name = t.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                result.append(TodoGroup(name: name.isEmpty ? "待办" : name))
                continue
            }
            var item: TodoItem?
            for p in ["- [ ] ", "* [ ] "] where t.hasPrefix(p) { item = TodoItem(title: String(t.dropFirst(p.count))) }
            for p in ["- [x] ", "- [X] ", "* [x] ", "* [X] "] where t.hasPrefix(p) {
                item = TodoItem(title: String(t.dropFirst(p.count)), done: true)
            }
            if let it = item {
                if result.isEmpty { result.append(TodoGroup(name: "待办")) }
                result[result.count - 1].items.append(it)
            }
        }
        return result.isEmpty ? nil : result
    }

    // MARK: 统计

    var allItems: [TodoItem] { groups.flatMap { $0.items } }
    var undoneCount: Int { allItems.filter { !$0.done }.count }
    var doneCount: Int { allItems.filter { $0.done }.count }
    var progress: Double {
        let total = allItems.count
        return total == 0 ? 0 : Double(doneCount) / Double(total)
    }

    // MARK: 待办操作

    private func locate(_ id: UUID) -> (Int, Int)? {
        for (g, group) in groups.enumerated() {
            if let i = group.items.firstIndex(where: { $0.id == id }) { return (g, i) }
        }
        return nil
    }

    func toggle(_ id: UUID) {
        guard let (g, i) = locate(id) else { return }
        groups[g].items[i].done.toggle()
    }

    func deleteItem(_ id: UUID) {
        guard let (g, i) = locate(id) else { return }
        groups[g].items.remove(at: i)
    }

    func setTitle(_ id: UUID, _ title: String) {
        guard let (g, i) = locate(id) else { return }
        groups[g].items[i].title = title
    }

    func setDue(_ id: UUID, _ due: Date?) {
        guard let (g, i) = locate(id) else { return }
        var item = groups[g].items[i]
        item.due = due
        item.notified = false
        groups[g].items[i] = item
    }

    @discardableResult
    func addItem(_ title: String, to groupID: UUID?, due: Date? = nil, after: UUID? = nil) -> UUID {
        if groups.isEmpty { groups.append(TodoGroup(name: "待办")) }
        let gi = groupID.flatMap { id in groups.firstIndex(where: { $0.id == id }) } ?? 0
        let item = TodoItem(title: title, due: due)
        var g = groups[gi]
        if let a = after, let ai = g.items.firstIndex(where: { $0.id == a }) {
            g.items.insert(item, at: ai + 1)
        } else {
            g.items.insert(item, at: 0)
        }
        g.collapsed = false
        groups[gi] = g
        return item.id
    }

    /// 移动待办：放到 group 中 target 之前；target 为 nil 时放到末尾
    func move(item id: UUID, toGroup gid: UUID, before target: UUID?) {
        if target == id { return }
        var gs = groups
        guard let gFrom = gs.firstIndex(where: { $0.items.contains(where: { $0.id == id }) }),
              let iFrom = gs[gFrom].items.firstIndex(where: { $0.id == id }) else { return }
        let item = gs[gFrom].items.remove(at: iFrom)
        guard let gTo = gs.firstIndex(where: { $0.id == gid }) else { return }
        var idx = gs[gTo].items.count
        if let t = target, let ti = gs[gTo].items.firstIndex(where: { $0.id == t }) { idx = ti }
        gs[gTo].items.insert(item, at: idx)
        gs[gTo].collapsed = false
        groups = gs
    }

    func clearDone() {
        var gs = groups
        for i in gs.indices { gs[i].items.removeAll { $0.done } }
        groups = gs
    }

    func removeEmptyItems() {
        var gs = groups
        for i in gs.indices {
            gs[i].items.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        if gs != groups { groups = gs }
    }

    func markNotified(_ ids: [UUID]) {
        var gs = groups
        for g in gs.indices {
            for i in gs[g].items.indices where ids.contains(gs[g].items[i].id) {
                gs[g].items[i].notified = true
            }
        }
        groups = gs
    }

    // MARK: 分组操作

    @discardableResult
    func addGroup(_ name: String = "新分组") -> UUID {
        let g = TodoGroup(name: name)
        groups.append(g)
        return g.id
    }

    func renameGroup(_ id: UUID, _ name: String) {
        guard let g = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[g].name = name
    }

    func deleteGroup(_ id: UUID) {
        groups.removeAll { $0.id == id }
    }

    func toggleCollapse(_ id: UUID) {
        guard let g = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[g].collapsed.toggle()
    }

    func group(_ id: UUID?) -> TodoGroup? {
        guard let id = id else { return nil }
        return groups.first(where: { $0.id == id })
    }
}
