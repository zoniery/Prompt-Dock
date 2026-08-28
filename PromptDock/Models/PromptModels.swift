import Foundation

struct PromptCategory: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var sortOrder: Int

    init(id: UUID = UUID(), name: String, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
    }
}

struct PromptTemplate: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var body: String
    var categoryID: UUID?
    var tags: [String]
    var isFavorite: Bool
    var createdAt: Date
    var updatedAt: Date
    var useCount: Int
    var lastUsedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        body: String,
        categoryID: UUID? = nil,
        tags: [String] = [],
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        useCount: Int = 0,
        lastUsedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.categoryID = categoryID
        self.tags = tags
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.useCount = useCount
        self.lastUsedAt = lastUsedAt
    }
}

struct PromptLibrary: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var categories: [PromptCategory]
    var prompts: [PromptTemplate]

    init(
        schemaVersion: Int = PromptLibrary.currentSchemaVersion,
        categories: [PromptCategory] = [],
        prompts: [PromptTemplate] = []
    ) {
        self.schemaVersion = schemaVersion
        self.categories = categories
        self.prompts = prompts
    }

    static func starterLibrary(now: Date = Date()) -> PromptLibrary {
        let learning = PromptCategory(name: "学习", sortOrder: 0)
        let problemSolving = PromptCategory(name: "解决问题", sortOrder: 1)
        let decisions = PromptCategory(name: "做出决策", sortOrder: 2)

        return PromptLibrary(
            categories: [learning, problemSolving, decisions],
            prompts: [
                PromptTemplate(
                    title: "苏格拉底式拆解",
                    body: "请不要直接给出答案。先通过一组循序渐进的问题，帮助我澄清目标、事实、假设、约束和判断标准。每次只问一个最关键的问题；信息充分后，再总结我的真实问题并给出下一步行动。",
                    categoryID: learning.id,
                    tags: ["思考", "提问"],
                    isFavorite: true,
                    createdAt: now,
                    updatedAt: now
                ),
                PromptTemplate(
                    title: "系统化故障排查",
                    body: "请把这个故障按“现象、可复现步骤、已确认事实、待验证假设、最小诊断动作、修复方案、验证标准、回滚方案”依次拆解。优先执行低风险、信息增益最高的检查，不要在证据不足时直接归因。",
                    categoryID: problemSolving.id,
                    tags: ["工程", "排查"],
                    createdAt: now,
                    updatedAt: now
                ),
                PromptTemplate(
                    title: "三视角决策",
                    body: "请为这个决策选择三个真正互补的专业视角。让每个视角分别说明最推荐路径、最容易忽略的风险，以及什么新证据会改变判断；然后找出共同事实、真实分歧和分歧背后的假设，最后给出综合建议、适用条件、最大风险、退出条件和第一步行动。",
                    categoryID: decisions.id,
                    tags: ["决策", "多视角"],
                    isFavorite: true,
                    createdAt: now,
                    updatedAt: now
                )
            ]
        )
    }

    mutating func normalize() {
        categories = categories
            .map { category in
                var copy = category
                copy.name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return copy
            }
            .sorted {
                if $0.sortOrder == $1.sortOrder {
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                return $0.sortOrder < $1.sortOrder
            }

        for index in categories.indices {
            categories[index].sortOrder = index
        }

        prompts = prompts.map { prompt in
            var copy = prompt
            copy.title = copy.title.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.body = copy.body.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.tags = Array(
                Set(copy.tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
            ).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            copy.useCount = max(0, copy.useCount)
            return copy
        }
    }

    func validate() throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PromptLibraryValidationError.unsupportedSchema(schemaVersion)
        }

        let categoryIDs = categories.map(\.id)
        guard Set(categoryIDs).count == categoryIDs.count else {
            throw PromptLibraryValidationError.duplicateCategoryID
        }

        let normalizedCategoryNames = categories.map {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).localizedLowercase
        }
        guard !normalizedCategoryNames.contains(where: \.isEmpty) else {
            throw PromptLibraryValidationError.emptyCategoryName
        }
        guard Set(normalizedCategoryNames).count == normalizedCategoryNames.count else {
            throw PromptLibraryValidationError.duplicateCategoryName
        }

        let promptIDs = prompts.map(\.id)
        guard Set(promptIDs).count == promptIDs.count else {
            throw PromptLibraryValidationError.duplicatePromptID
        }

        let knownCategoryIDs = Set(categoryIDs)
        for prompt in prompts {
            guard !prompt.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw PromptLibraryValidationError.emptyPromptTitle(prompt.id)
            }
            guard !prompt.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw PromptLibraryValidationError.emptyPromptBody(prompt.id)
            }
            if let categoryID = prompt.categoryID, !knownCategoryIDs.contains(categoryID) {
                throw PromptLibraryValidationError.invalidCategoryReference(prompt.id)
            }
        }
    }
}

enum PromptLibraryValidationError: LocalizedError, Equatable {
    case unsupportedSchema(Int)
    case duplicateCategoryID
    case duplicateCategoryName
    case emptyCategoryName
    case duplicatePromptID
    case emptyPromptTitle(UUID)
    case emptyPromptBody(UUID)
    case invalidCategoryReference(UUID)

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "不支持提示词库版本 \(version)。"
        case .duplicateCategoryID:
            return "提示词库包含重复的分类 ID。"
        case .duplicateCategoryName:
            return "提示词库包含重名分类。"
        case .emptyCategoryName:
            return "分类名称不能为空。"
        case .duplicatePromptID:
            return "提示词库包含重复的提示词 ID。"
        case .emptyPromptTitle:
            return "提示词标题不能为空。"
        case .emptyPromptBody:
            return "提示词正文不能为空。"
        case .invalidCategoryReference:
            return "提示词引用了不存在的分类。"
        }
    }
}
