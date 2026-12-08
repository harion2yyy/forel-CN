import Foundation

public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    case ocr, libraryImports
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .ocr: L10n.string("free_plan_text_recognition_ocr")
        case .libraryImports: L10n.string("free_plan_media_library_imports")
        }
    }
    public var benefit: String {
        switch self {
        case .ocr: L10n.string("free_plan_organize_scanned_pdfs_images")
        case .libraryImports: L10n.string("free_plan_import_matching_files_directly")
        }
    }
}

/// Local development override: all features and folder limits unlocked.
public enum FreePlan {
    public static let folderLimit = Int.max
    public static let monthlyFileLimit = Int.max

    public static func requiredFeature(for action: ActionKind) -> ProFeature? {
        nil
    }

    public static func requiredFeature(for rule: Rule) -> ProFeature? {
        nil
    }

    public static func validate(_ rule: Rule, isPro: Bool) throws {
        // No Pro feature restriction in local development build.
    }

    public static func canAddFolder(count: Int, isPro: Bool) -> Bool {
        true
    }

    public static func allows(folderID: String, folders: [WatchedFolder], isPro: Bool) -> Bool {
        true
    }
}

public enum FreePlanError: Error, LocalizedError, Equatable {
    case folderLimit, proFolder, monthlyFileLimit
    case feature(ProFeature)
    public var errorDescription: String? {
        switch self {
        case .folderLimit: L10n.string("free_plan_two_folders_limit")
        case .proFolder: L10n.string("free_plan_folder_outside_free_allowance")
        case .monthlyFileLimit: L10n.string("free_plan_forel_free_reached_limit")
        case .feature(let feature): L10n.string("free_plan_requires_forel_pro_rule", feature.title)
        }
    }
}

extension Database {
    public func insertFolder(_ folder: WatchedFolder, isPro: Bool) throws {
        try insertFolder(folder)
    }

    public func insertRule(_ rule: Rule, isPro: Bool) throws {
        try insertRule(rule)
    }

    public func updateRule(_ rule: Rule, isPro: Bool) throws {
        try updateRule(rule)
    }

    public func executionRules(folderID: String, isPro: Bool) throws -> [Rule] {
        try listRules(folderId: folderID).filter { $0.enabled && $0.isSupported }
    }
}
