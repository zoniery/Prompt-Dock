import AppKit
import SwiftUI
import UniformTypeIdentifiers

private enum SidebarSelection: Hashable {
    case all
    case favorites
    case recent
    case uncategorized
    case category(UUID)
}

struct PromptLibraryView: View {
    @EnvironmentObject private var store: PromptStore

    @State private var sidebarSelection: SidebarSelection? = .all
    @State private var selectedPromptID: UUID?
    @State private var searchText = ""
    @State private var categoryEditor: CategoryEditorContext?
    @State private var pendingCategoryDeletion: PromptCategory?
    @State private var showPromptDeletionConfirmation = false

    private var filteredPrompts: [PromptTemplate] {
        let scoped: [PromptTemplate]
        switch sidebarSelection ?? .all {
        case .all:
            scoped = store.library.prompts
        case .favorites:
            scoped = store.library.prompts.filter(\.isFavorite)
        case .recent:
            scoped = store.library.prompts.filter { $0.lastUsedAt != nil }
        case .uncategorized:
            scoped = store.library.prompts.filter { $0.categoryID == nil }
        case .category(let id):
            scoped = store.library.prompts.filter { $0.categoryID == id }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched: [PromptTemplate]
        if query.isEmpty {
            searched = scoped
        } else {
            searched = scoped.filter { prompt in
                prompt.title.localizedCaseInsensitiveContains(query)
                    || prompt.body.localizedCaseInsensitiveContains(query)
                    || prompt.tags.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }

        if sidebarSelection == .recent {
            return searched.sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }
        }
        return searched.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 178, ideal: 210, max: 260)
        } content: {
            promptList
                .navigationSplitViewColumnWidth(min: 250, ideal: 300, max: 380)
        } detail: {
            editor
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "搜索标题、正文或标签")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: addPrompt) {
                    Label("新建提示词", systemImage: "plus")
                }
                Menu {
                    Button("导入提示词库…", action: importLibrary)
                    Button("导出提示词库…", action: exportLibrary)
                    Divider()
                    Button("在 Finder 中显示数据文件", action: revealLibrary)
                } label: {
                    Label("更多", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $categoryEditor) { context in
            CategoryNameSheet(
                title: context.categoryID == nil ? "新建分类" : "重命名分类",
                initialName: context.initialName
            ) { name in
                if let id = context.categoryID {
                    store.renameCategory(id: id, name: name)
                } else if let id = store.addCategory(name: name) {
                    sidebarSelection = .category(id)
                }
            }
        }
        .alert("删除分类？", isPresented: categoryDeletionPresented, presenting: pendingCategoryDeletion) { category in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.deleteCategory(id: category.id)
                if sidebarSelection == .category(category.id) {
                    sidebarSelection = .uncategorized
                }
            }
        } message: { category in
            Text("“\(category.name)”中的提示词会移到“未分类”，不会随分类一起删除。")
        }
        .alert("删除提示词？", isPresented: $showPromptDeletionConfirmation) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive, action: deleteSelectedPrompt)
        } message: {
            Text("此操作无法撤销。")
        }
        .alert("操作失败", isPresented: errorPresented) {
            Button("好") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "发生未知错误。")
        }
        .onChange(of: filteredPrompts.map(\.id)) { ids in
            if let selectedPromptID, !ids.contains(selectedPromptID) {
                self.selectedPromptID = ids.first
            } else if selectedPromptID == nil {
                selectedPromptID = ids.first
            }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $sidebarSelection) {
                Section("资料库") {
                    Label("全部提示词", systemImage: "square.grid.2x2")
                        .tag(SidebarSelection.all)
                    Label("收藏", systemImage: "star.fill")
                        .tag(SidebarSelection.favorites)
                    Label("最近使用", systemImage: "clock")
                        .tag(SidebarSelection.recent)
                    Label("未分类", systemImage: "tray")
                        .tag(SidebarSelection.uncategorized)
                }

                Section("分类") {
                    ForEach(store.sortedCategories) { category in
                        Label(category.name, systemImage: "folder")
                            .tag(SidebarSelection.category(category.id))
                            .contextMenu {
                                Button("重命名…") {
                                    categoryEditor = CategoryEditorContext(
                                        categoryID: category.id,
                                        initialName: category.name
                                    )
                                }
                                Button("删除…", role: .destructive) {
                                    pendingCategoryDeletion = category
                                }
                            }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()
            HStack {
                Button {
                    categoryEditor = CategoryEditorContext(categoryID: nil, initialName: "")
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .buttonStyle(.borderless)
                .help("新建分类")

                Spacer()

                Text("\(store.library.prompts.count) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
        }
    }

    private var promptList: some View {
        VStack(spacing: 0) {
            if filteredPrompts.isEmpty {
                EmptyLibraryView(
                    hasSearch: !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    addAction: addPrompt
                )
            } else {
                List(filteredPrompts, selection: $selectedPromptID) { prompt in
                    PromptRow(prompt: prompt)
                        .tag(prompt.id)
                        .contextMenu {
                            Button(prompt.isFavorite ? "取消收藏" : "收藏") {
                                store.toggleFavorite(id: prompt.id)
                            }
                            Button("创建副本") {
                                selectedPromptID = store.duplicatePrompt(id: prompt.id)
                            }
                            Divider()
                            Button("删除…", role: .destructive) {
                                selectedPromptID = prompt.id
                                showPromptDeletionConfirmation = true
                            }
                        }
                }
                .listStyle(.inset)
            }

            Divider()
            HStack(spacing: 12) {
                Button(action: addPrompt) {
                    Image(systemName: "plus")
                }
                .help("新建提示词")

                Button(action: duplicateSelectedPrompt) {
                    Image(systemName: "plus.square.on.square")
                }
                .disabled(selectedPromptID == nil)
                .help("创建副本")

                Button {
                    showPromptDeletionConfirmation = selectedPromptID != nil
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(selectedPromptID == nil)
                .help("删除提示词")

                Spacer()
                Text("\(filteredPrompts.count) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .frame(height: 36)
        }
    }

    @ViewBuilder
    private var editor: some View {
        VStack(spacing: 0) {
            if let prompt = store.prompt(id: selectedPromptID) {
                PromptEditorView(prompt: prompt, categories: store.sortedCategories) { updated in
                    store.updatePrompt(updated)
                }
                .id("\(prompt.id.uuidString)-\(prompt.updatedAt.timeIntervalSinceReferenceDate)")
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 38, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("选择一条提示词开始编辑")
                        .font(.title3)
                    Text("提示词只保存在这台 Mac 上。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let notice = store.noticeMessage {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(notice)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        store.noticeMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(.regularMaterial)
            }
        }
        .onAppear {
            if selectedPromptID == nil {
                selectedPromptID = filteredPrompts.first?.id
            }
        }
    }

    private var categoryDeletionPresented: Binding<Bool> {
        Binding(
            get: { pendingCategoryDeletion != nil },
            set: { if !$0 { pendingCategoryDeletion = nil } }
        )
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )
    }

    private func addPrompt() {
        let categoryID: UUID?
        if case .category(let id) = sidebarSelection {
            categoryID = id
        } else {
            categoryID = nil
        }
        let id = store.addPrompt(categoryID: categoryID)
        selectedPromptID = id
    }

    private func duplicateSelectedPrompt() {
        guard let selectedPromptID else { return }
        self.selectedPromptID = store.duplicatePrompt(id: selectedPromptID)
    }

    private func deleteSelectedPrompt() {
        guard let selectedPromptID else { return }
        let ids = filteredPrompts.map(\.id)
        let currentIndex = ids.firstIndex(of: selectedPromptID) ?? 0
        store.deletePrompt(id: selectedPromptID)
        let remaining = filteredPrompts.map(\.id)
        self.selectedPromptID = remaining.isEmpty ? nil : remaining[min(currentIndex, remaining.count - 1)]
    }

    private func importLibrary() {
        let panel = NSOpenPanel()
        panel.title = "导入 PromptDock 提示词库"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.importLibrary(from: url)
        sidebarSelection = .all
        selectedPromptID = store.library.prompts.first?.id
    }

    private func exportLibrary() {
        let panel = NSSavePanel()
        panel.title = "导出 PromptDock 提示词库"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "PromptDock-library-\(Self.exportDateFormatter.string(from: Date())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.exportLibrary(to: url)
    }

    private func revealLibrary() {
        let url = store.persistence.libraryURL
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private static let exportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private struct PromptRow: View {
    let prompt: PromptTemplate

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: prompt.isFavorite ? "star.fill" : "text.quote")
                .foregroundStyle(prompt.isFavorite ? Color.yellow : Color.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text(prompt.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(prompt.body.replacingOccurrences(of: "\n", with: " "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if !prompt.tags.isEmpty {
                    Text(prompt.tags.prefix(3).map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if prompt.useCount > 0 {
                Text("\(prompt.useCount)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct EmptyLibraryView: View {
    let hasSearch: Bool
    let addAction: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: hasSearch ? "magnifyingglass" : "text.badge.plus")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text(hasSearch ? "没有匹配的提示词" : "这里还没有提示词")
                .font(.headline)
            if !hasSearch {
                Button("新建提示词", action: addAction)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PromptEditorView: View {
    @State private var draft: PromptTemplate
    @State private var tagsText: String
    let categories: [PromptCategory]
    let onSave: (PromptTemplate) -> Void

    init(prompt: PromptTemplate, categories: [PromptCategory], onSave: @escaping (PromptTemplate) -> Void) {
        _draft = State(initialValue: prompt)
        _tagsText = State(initialValue: prompt.tags.joined(separator: ", "))
        self.categories = categories
        self.onSave = onSave
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                TextField("提示词标题", text: $draft.title)
                    .font(.title2.weight(.semibold))
                    .textFieldStyle(.plain)
                Toggle(isOn: $draft.isFavorite) {
                    Image(systemName: draft.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(draft.isFavorite ? .yellow : .secondary)
                }
                .toggleStyle(.button)
                .help(draft.isFavorite ? "取消收藏" : "收藏")
            }

            HStack(spacing: 16) {
                Picker("分类", selection: $draft.categoryID) {
                    Text("未分类").tag(Optional<UUID>.none)
                    ForEach(categories) { category in
                        Text(category.name).tag(Optional(category.id))
                    }
                }
                .frame(maxWidth: 280)

                TextField("标签（用逗号分隔）", text: $tagsText)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("提示词正文")
                    .font(.headline)
                TextEditor(text: $draft.body)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(9)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                    }
            }
            .frame(maxHeight: .infinity)

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("使用 \(draft.useCount) 次")
                    if let lastUsedAt = draft.lastUsedAt {
                        Text("上次使用：\(lastUsedAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                Spacer()
                Button("保存") {
                    draft.tags = parseTags(tagsText)
                    onSave(draft)
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
            }
        }
        .padding(22)
    }

    private func parseTags(_ value: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",，\n")
        return value.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

private struct CategoryEditorContext: Identifiable {
    let id = UUID()
    let categoryID: UUID?
    let initialName: String
}

private struct CategoryNameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State private var name: String
    let onSave: (String) -> Void

    init(title: String, initialName: String, onSave: @escaping (String) -> Void) {
        self.title = title
        _name = State(initialValue: initialName)
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.title2.weight(.semibold))
            TextField("分类名称", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("取消", role: .cancel) { dismiss() }
                Button("保存", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 380)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSave(trimmed)
        dismiss()
    }
}
