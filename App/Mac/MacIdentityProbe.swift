import Darwin
import Foundation
import IOKit
import SystemConfiguration

struct MacIdentitySnapshot: Equatable {
    var modelIdentifier: String
    var marketingName: String?
    var computerName: String
    var decision: MacFamilyDecision
}

enum MacIdentityProbe {
    static func snapshot() -> MacIdentitySnapshot {
        let model = modelIdentifier()
        var marketing = marketingNameFromPlists(model)
        var decision = decideMacFamily(modelIdentifier: model, marketingName: marketing)
        if decision == .unknown {
            if let profiled = marketingNameFromProfiler() {
                marketing = profiled
                decision = decideMacFamily(modelIdentifier: model, marketingName: marketing)
            }
        }
        return MacIdentitySnapshot(
            modelIdentifier: model,
            marketingName: marketing,
            computerName: computerName(),
            decision: decision
        )
    }

    private static func modelIdentifier() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let property = IORegistryEntryCreateCFProperty(service, "model" as CFString, kCFAllocatorDefault, 0) {
                let value = property.takeRetainedValue()
                if let data = value as? Data {
                    let text = String(data: data, encoding: .utf8)?
                        .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
                    if let text, !text.isEmpty { return text }
                }
                if let text = value as? String, !text.isEmpty { return text }
            }
        }
        return sysctlString("hw.model")
    }

    private static func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }

    private static func computerName() -> String {
        if let name = SCDynamicStoreCopyComputerName(nil, nil) as String?, !name.isEmpty {
            return name
        }
        return Host.current().localizedName ?? "Mac"
    }

    private static let plistPaths = [
        "/System/Library/PrivateFrameworks/ServerInformation.framework/Versions/A/Resources/English.lproj/SIMachineAttributes.plist",
        "/System/Library/PrivateFrameworks/ServerInformation.framework/Versions/A/Resources/en.lproj/SIMachineAttributes.plist",
        "/System/Library/PrivateFrameworks/ServerInformation.framework/Resources/English.lproj/SIMachineAttributes.plist"
    ]

    private static func marketingNameFromPlists(_ model: String) -> String? {
        for path in plistPaths {
            guard let root = NSDictionary(contentsOfFile: path),
                  let node = root[model] else { continue }
            if let best = bestMarketingString(in: node) {
                return best
            }
        }
        return nil
    }

    private static func bestMarketingString(in node: Any) -> String? {
        let strings = collectStrings(node)
        return strings.max { score($0) < score($1) }.flatMap { score($0) > 0 ? $0 : nil }
    }

    private static func collectStrings(_ node: Any) -> [String] {
        if let text = node as? String { return [text] }
        if let list = node as? [Any] { return list.flatMap(collectStrings) }
        if let dict = node as? [String: Any] { return dict.values.flatMap(collectStrings) }
        if let dict = node as? NSDictionary {
            return dict.allValues.flatMap { collectStrings($0) }
        }
        return []
    }

    private static func score(_ text: String) -> Int {
        let value = text.lowercased()
        if value.contains("mac mini") || value.contains("macbook") || value.contains("imac")
            || value.contains("mac studio") || value.contains("mac pro") {
            return 100 + text.count
        }
        if value.contains("mac") { return text.count }
        return 0
    }

    private static func marketingNameFromProfiler() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPHardwareDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let deadline = Date().addingTimeInterval(8)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["SPHardwareDataType"] as? [[String: Any]],
              let row = rows.first else { return nil }
        let name = (row["machine_name"] as? String) ?? (row["model_name"] as? String)
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
