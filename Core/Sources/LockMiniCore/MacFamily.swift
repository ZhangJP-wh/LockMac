import Foundation

public enum MacFamilyDecision: Equatable, Sendable {
    case allow
    case refuseNotebook
    case refuseOther
    case unknown
}

/// Model identifiers that are Mac minis. Mac14,3 is the 2023 M2 Mac mini.
/// Apple silicon model numbers are shared across families, so Mac14,2 (MacBook Air)
/// must never be treated as a neighbor of Mac14,3.
public let knownMacMiniModelIDs: Set<String> = [
    "Macmini5,1", "Macmini5,2", "Macmini5,3",
    "Macmini6,1", "Macmini6,2",
    "Macmini7,1",
    "Macmini8,1",
    "Macmini9,1",
    "Mac14,3",
    "Mac14,12",
    "Mac16,10",
    "Mac16,11"
]

private enum IDKind {
    case mini
    case notebook
    case other
    case unknown
}

private enum MarketingHint {
    case mini
    case notebook
    case other
    case none
}

public func decideMacFamily(modelIdentifier: String, marketingName: String?) -> MacFamilyDecision {
    let idKind = classifyIdentifier(modelIdentifier)
    let marketing = classifyMarketingName(marketingName)

    if idKind == .notebook || marketing == .notebook {
        return .refuseNotebook
    }
    if idKind == .other || marketing == .other {
        return .refuseOther
    }
    if idKind == .mini || marketing == .mini {
        return .allow
    }
    return .unknown
}

private func classifyIdentifier(_ raw: String) -> IDKind {
    let model = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if model.hasPrefix("MacBook") {
        return .notebook
    }
    if model.hasPrefix("iMac") || model.hasPrefix("MacPro") {
        return .other
    }
    if model.hasPrefix("Macmini") || knownMacMiniModelIDs.contains(model) {
        return .mini
    }
    if knownNotebookIDs.contains(model) {
        return .notebook
    }
    if knownOtherIDs.contains(model) {
        return .other
    }
    return .unknown
}

private let knownNotebookIDs: Set<String> = [
    "MacBookAir9,1", "MacBookAir10,1",
    "Mac14,2", "Mac14,15",
    "Mac15,12", "Mac15,13",
    "Mac16,12", "Mac16,13",
    "Mac14,5", "Mac14,6", "Mac14,7", "Mac14,9", "Mac14,10",
    "Mac15,3", "Mac15,6", "Mac15,7", "Mac15,8", "Mac15,9", "Mac15,10", "Mac15,11",
    "Mac16,1", "Mac16,5", "Mac16,6", "Mac16,7", "Mac16,8"
]

private let knownOtherIDs: Set<String> = [
    "Mac15,4",
    "Mac13,1", "Mac13,2", "Mac14,13", "Mac14,14", "Mac15,14", "Mac16,9",
    "Mac14,8",
    "iMacPro1,1"
]

private func classifyMarketingName(_ name: String?) -> MarketingHint {
    guard let name else { return .none }
    let value = name.lowercased()
    if value.contains("macbook") {
        return .notebook
    }
    if value.contains("mac mini") {
        return .mini
    }
    if value.contains("imac") || value.contains("mac pro") || value.contains("mac studio") {
        return .other
    }
    return .none
}
