import Foundation
import Testing
@testable import VGNStudio

/// Release-readiness checks for the three supported interface languages.
@Suite struct LocalizationTests {
    private static let languages = ["zh-Hant", "zh-Hans", "en"]

    @Test func everyTableEntryHasAllThreeLanguages() {
        for (key, entry) in L10n.table {
            for language in Self.languages {
                let value = entry[language] ?? ""
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "Missing \(language) for L10n key '\(key)'")
            }
            #expect(Set(entry.keys) == Set(Self.languages), "Unexpected language set for '\(key)'")
        }
    }

    @Test func formatSpecifiersMatchAcrossLanguages() {
        let regex = try! NSRegularExpression(pattern: "%%|%(?:\\d+\\$)?[@dfs]")
        func specifiers(_ value: String) -> [String] {
            let ns = value as NSString
            return regex.matches(in: value, range: NSRange(location: 0, length: ns.length)).map {
                ns.substring(with: $0.range)
            }.filter { $0 != "%%" }
        }
        for (key, entry) in L10n.table {
            guard let base = entry["zh-Hant"] else { continue }
            let expected = specifiers(base)
            for language in ["zh-Hans", "en"] {
                #expect(specifiers(entry[language] ?? "") == expected,
                        "Format placeholders differ for '\(key)' in \(language)")
            }
        }
    }

    @Test func everyReferencedKeyExistsInTheTable() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sources = root.appendingPathComponent("Sources/VGNStudio")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        let pattern = try NSRegularExpression(pattern: #"(?:\.tr|L10n\.(?:text|format)|L10n\.text|tr)\(\s*\"([A-Za-z0-9]+)\""#)
        var checked = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range(at: 1), in: text) else { continue }
                let key = String(text[range])
                checked += 1
                #expect(L10n.table[key] != nil, "Key '\(key)' used in \(file.lastPathComponent) is missing")
            }
        }
        #expect(checked > 100, "Expected to scan the localized UI call sites")
        for dynamicKey in ["hudPinnedStatus", "hudShowStatus", "onState", "offState", "addStageBtn", "removeStageBtn"] {
            #expect(L10n.table[dynamicKey] != nil)
        }
    }

    @Test func appDisplayNamesStayLocalized() {
        #expect(AppLanguage.allCases.map(\.shortName) == ["繁體", "简体", "EN"])
        #expect(AppLanguage.allCases.map(\.fullName) == ["繁體中文", "简体中文", "English"])
        #expect(AppInfo.version == "1.0.0")
        #expect(AppInfo.build == "13")
    }
}
