import Combine
import Foundation

final class PromptStore: ObservableObject {
    @Published private(set) var library: PromptLibrary
    @Published var noticeMessage: String?
    @Published var errorMessage: String?

    let persistence: LibraryPersistence

    init(persistence: LibraryPersistence = LibraryPersistence()) {
        self.persistence = persistence

        do {
            let result = try persistence.loadOrCreate()
            library = result.library
            noticeMessage = result.recoveryMessage
        } catch {
            library = PromptLibrary.starterLibrary()
            errorMessage = "无法打开提示词库：\(error.localizedDescription)"
        }
    }

    var sortedCategories: [PromptCategory] {
        library.categories.sorted {
            if $0.sortOrder == $1.sortOrder {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            return $0.sortOrder < $1.sortOrder
        }
    }

    func prompt(id: UUID?) -> PromptTemplate? {
        guard let id else { return nil }
        return library.prompts.first { $0.id == id }
    }

    @discardableResult
    func addPrompt(categoryID: UUID? = nil) -> UUID {
        let prompt = PromptTemplate(
            title: "新提示词",
            body: "请在这里输入提示词正文。",
            categoryID: categoryID
        )
        library.prompts.append(prompt)
        persist(notice: "已新建提示词。")
        return prompt.id
    }

    @discardableResult
    func duplicatePrompt(id: UUID) -> UUID? {
        guard let original = prompt(id: id) else { return nil }
        let now = Date()
        let duplicate = PromptTemplate(
            title: "\(original.title) 副本",
            body: original.body,
            categoryID: original.categoryID,
            tags: original.tags,
            isFavorite: false,
            createdAt: now,
            updatedAt: now
        )
        library.prompts.append(duplicate)
        persist(notice: "已创建提示词副本。")
        return duplicate.id
    }

    func updatePrompt(_ updated: PromptTemplate) {
        guard let index = library.prompts.firstIndex(where: { $0.id == updated.id }) else { return }
        var normalized = updated
        normalized.updatedAt = Date()
        normalized.title = normalized.title.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.body = normalized.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.title.isEmpty, !normalized.body.isEmpty else {
            errorMessage = "标题和正文不能为空。"
            return
        }
        library.prompts[index] = normalized
        persist(notice: "已保存提示词。")
    }

    func deletePrompt(id: UUID) {
        guard let index = library.prompts.firstIndex(where: { $0.id == id }) else { return }
        library.prompts.remove(at: index)
        persist(notice: "已删除提示词。")
    }

    func toggleFavorite(id: UUID) {
        guard let index = library.prompts.firstIndex(where: { $0.id == id }) else { return }
        library.prompts[index].isFavorite.toggle()
        library.prompts[index].updatedAt = Date()
        persist()
    }

    func markUsed(id: UUID) {
        guard let index = library.prompts.firstIndex(where: { $0.id == id }) else { return }
        library.prompts[index].useCount += 1
        library.prompts[index].lastUsedAt = Date()
        persist()
    }

    @discardableResult
    func addCategory(name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "分类名称不能为空。"
            return nil
        }
        guard !library.categories.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            errorMessage = "已经存在同名分类。"
            return nil
        }
        let category = PromptCategory(name: trimmed, sortOrder: library.categories.count)
        library.categories.append(category)
        persist(notice: "已新建分类。")
        return category.id
    }

    func renameCategory(id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "分类名称不能为空。"
            return
        }
        guard !library.categories.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            errorMessage = "已经存在同名分类。"
            return
        }
        guard let index = library.categories.firstIndex(where: { $0.id == id }) else { return }
        library.categories[index].name = trimmed
        persist(notice: "已重命名分类。")
    }

    func deleteCategory(id: UUID) {
        guard library.categories.contains(where: { $0.id == id }) else { return }
        library.categories.removeAll { $0.id == id }
        for index in library.prompts.indices where library.prompts[index].categoryID == id {
            library.prompts[index].categoryID = nil
            library.prompts[index].updatedAt = Date()
        }
        persist(notice: "已删除分类；其中的提示词已移到“未分类”。")
    }

    func importLibrary(from url: URL) {
        do {
            library = try persistence.importLibrary(from: url)
            noticeMessage = "已导入 \(library.prompts.count) 条提示词。"
        } catch {
            errorMessage = "导入失败：\(error.localizedDescription)"
        }
    }

    func exportLibrary(to url: URL) {
        do {
            try persistence.exportLibrary(library, to: url)
            noticeMessage = "提示词库已导出。"
        } catch {
            errorMessage = "导出失败：\(error.localizedDescription)"
        }
    }

    func clearMessages() {
        noticeMessage = nil
        errorMessage = nil
    }

    private func persist(notice: String? = nil) {
        do {
            try persistence.save(library)
            if let notice { noticeMessage = notice }
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
    }
}
