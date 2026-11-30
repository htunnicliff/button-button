import Foundation
import Testing

@testable import ButtonButton

/// Parses every keyboard definition VIA publishes, to find layouts ButtonButton can't read.
///
/// Opt-in, because it downloads ~2,000 files on first run (cached in the temp folder afterwards):
///
///     BUTTONBUTTON_CORPUS=1 swift test --filter DefinitionCorpusTests
///
/// Set BUTTONBUTTON_VIA_KEYBOARDS to a local checkout of github.com/the-via/keyboards to also parse the
/// source (KLE) definitions in its v3 folder. Nothing from either source is stored in this repository.
struct DefinitionCorpusTests {
    private static let environment = ProcessInfo.processInfo.environment
    private static let corpusEnabled = environment["BUTTONBUTTON_CORPUS"] == "1"
    private static let keyboardsCheckout = environment["BUTTONBUTTON_VIA_KEYBOARDS"]
    private var environment: [String: String] { Self.environment }

    @Test(.enabled(if: corpusEnabled, "Set BUTTONBUTTON_CORPUS=1 to run the corpus test"))
    func hostedLibraryDefinitionsParse() async throws {
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("ButtonButtonCorpus", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)

        let index = try await VIALibrary.supportedKeyboards()
        var targets: [(version: String, id: Int)] = index.v3.map { ("v3", $0) }
        let v3 = Set(index.v3)
        targets += index.v2.filter { !v3.contains($0) }.map { ("v2", $0) }

        var failures: [String] = []
        var parsed = 0
        try await withThrowingTaskGroup(of: (String, Result<KeyboardDefinition, Error>).self) { group in
            var iterator = targets.makeIterator()
            func enqueue() {
                guard let next = iterator.next() else { return }
                group.addTask {
                    let label = "\(next.version)/\(next.id)"
                    let file = cache.appendingPathComponent("\(next.version)-\(next.id).json")
                    do {
                        let data: Data
                        if let cached = try? Data(contentsOf: file) {
                            data = cached
                        } else {
                            data = try await VIALibrary.download(id: next.id, version: next.version)
                            try? data.write(to: file)
                        }
                        return (label, .success(try KeyboardDefinition.parse(data)))
                    } catch {
                        return (label, .failure(error))
                    }
                }
            }
            for _ in 0..<12 { enqueue() }
            while let (label, result) = try await group.next() {
                switch result {
                case .success(let definition):
                    parsed += 1
                    // Every key must be addressable and drawable.
                    for key in definition.placedKeys(choices: definition.layoutOptions.map { _ in 0 }) {
                        if key.row >= definition.rows || key.col >= definition.cols || !key.cx.isFinite || !key.cy.isFinite {
                            failures.append("\(label) \(definition.name): bad key \(key.row),\(key.col)")
                            break
                        }
                    }
                case .failure(let error):
                    failures.append("\(label): \(error.localizedDescription)")
                }
                enqueue()
            }
        }

        print("Corpus: parsed \(parsed) of \(targets.count) hosted definitions; \(failures.count) problems")
        for item in failures.prefix(40) { print("  ✗ \(item)") }
        // Allow a sliver of broken upstream files, but nothing systematic.
        #expect(Double(failures.count) / Double(max(targets.count, 1)) < 0.01)
    }

    @Test(.enabled(if: corpusEnabled, "Set BUTTONBUTTON_CORPUS=1 to run the corpus test"))
    func libraryLookup() async throws {
        let index = try await VIALibrary.supportedKeyboards()
        let known = try #require(index.v3.first)
        let data = try await VIALibrary.definition(vendorID: known >> 16, productID: known & 0xFFFF)
        #expect(throws: Never.self) { try KeyboardDefinition.parse(data) }

        // Keychron hosts the V10 Max's JSON itself, so VIA's library doesn't have it.
        do {
            _ = try await VIALibrary.definition(vendorID: 0x3434, productID: 0x09A0)
            Issue.record("expected notInLibrary")
        } catch VIALibrary.LibraryError.notInLibrary {}
    }

    @Test(.enabled(if: keyboardsCheckout != nil, "Set BUTTONBUTTON_VIA_KEYBOARDS to a checkout of the-via/keyboards"))
    func sourceDefinitionsParse() throws {
        let root = try #require(Self.keyboardsCheckout)
        let folder = URL(fileURLWithPath: root).appendingPathComponent("v3")
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else {
            Issue.record("No v3 folder at \(folder.path)")
            return
        }
        var total = 0
        var failures: [String] = []
        var unreadMenus: [String] = []
        var compared = 0
        var mismatches: [String] = []
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("ButtonButtonCorpus", isDirectory: true)
        for case let file as URL in files where file.pathExtension == "json" {
            total += 1
            do {
                let data = try Data(contentsOf: file)
                let definition = try KeyboardDefinition.parse(data)
                // A definition that lists menus should yield controls, or ButtonButton misread them.
                let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                if let menus = root?["menus"] as? [Any], !menus.isEmpty, definition.menuControls.isEmpty {
                    unreadMenus.append(file.lastPathComponent)
                }
                // VIA's library holds its own compiled parse of the same file: our keys must match it.
                if let vendor = definition.vendorID, let product = definition.productID {
                    let id = VIALibrary.vendorProductID(vendorID: vendor, productID: product)
                    let compiledFile = cache.appendingPathComponent("v3-\(id).json")
                    if let compiledData = try? Data(contentsOf: compiledFile),
                        let compiled = try? KeyboardDefinition.parse(compiledData)
                    {
                        compared += 1
                        let ours = Self.signature(definition)
                        let theirs = Self.signature(compiled)
                        if ours != theirs {
                            mismatches.append("\(file.lastPathComponent) (\(definition.name))")
                            if mismatches.count <= 4 {
                                let onlyOurs = Set(ours).subtracting(theirs).sorted().prefix(4)
                                let onlyTheirs = Set(theirs).subtracting(ours).sorted().prefix(4)
                                print(
                                    "  \(file.lastPathComponent) ours-only: \(Array(onlyOurs))\n    via-only: \(Array(onlyTheirs)) counts \(ours.count)/\(theirs.count)"
                                )
                            }
                        }
                    }
                }
            } catch {
                failures.append("\(file.lastPathComponent): \(error.localizedDescription)")
            }
        }
        print("Corpus: parsed \(total - failures.count) of \(total) source definitions; menus unread in \(unreadMenus.count)")
        print("Corpus: key positions differ from VIA's own parse in \(mismatches.count) of \(compared) keyboards")
        for item in mismatches.prefix(20) { print("  ≠ \(item)") }
        for item in unreadMenus.prefix(20) { print("  ? menus: \(item)") }
        for item in failures.prefix(40) { print("  ✗ \(item)") }
        #expect(Double(failures.count) / Double(max(total, 1)) < 0.01)
        #expect(Double(mismatches.count) / Double(max(compared, 1)) < 0.01)
    }

    /// What gets drawn for each layout choice: every key's matrix position, size and centre, rounded and
    /// order-independent. Centres are relative to the default layout's top-left, because VIA's compiler
    /// moves each layout to start at 0,0.
    private static func signature(_ definition: KeyboardDefinition) -> [String] {
        /// Rounds to 1/20 of a key so floating-point noise doesn't count as a difference.
        func snap(_ value: Double) -> Double { (value * 20).rounded() / 20 + 0 }
        let zeros = definition.layoutOptions.map { _ in 0 }
        var variants = [zeros]
        for (group, option) in definition.layoutOptions.enumerated() {
            for choice in 1..<max(option.choices.count, 1) {
                var choices = zeros
                choices[group] = choice
                variants.append(choices)
            }
        }
        let base = definition.placedKeys(choices: zeros)
        let minX = base.map { $0.cx - $0.w / 2 }.min() ?? 0
        let minY = base.map { $0.cy - $0.h / 2 }.min() ?? 0
        return variants.enumerated().flatMap { index, choices in
            definition.placedKeys(choices: choices).map { key in
                String(
                    format: "v%d %d,%d %.2f %.2f %.2f %.2f %.0f", index, key.row, key.col,
                    snap(key.cx - minX), snap(key.cy - minY), key.w, key.h, key.r)
            }
        }.sorted()
    }
}
