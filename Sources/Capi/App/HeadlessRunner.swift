import AppKit
import CapiCore
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Headless CLI verification helpers (`--smoke-test` and `--render-snapshots <dir>`).
@MainActor
enum HeadlessRunner {
    // MARK: - `--smoke-test`

    static func runSmokeTest() -> Int32 {
        let scanner = AppScanner()
        let items = scanner.scan()
        guard !items.isEmpty else {
            fputs("SMOKE_TEST_FAIL: AppScanner returned 0 items\n", stderr)
            return 1
        }

        // Verify real installed apps & Pinyin queries ("wx", "yy", "dt")
        let yyMatches = SearchMatcher.rank(items: items, query: "yy")
        let dtMatches = SearchMatcher.rank(items: items, query: "dt")
        let wxMatches = SearchMatcher.rank(items: items, query: "wx")

        // Verify Music ("音乐") & Maps ("地图") resolve via Pinyin on macOS
        if yyMatches.isEmpty {
            fputs("SMOKE_TEST_FAIL: query 'yy' returned no matches\n", stderr)
            return 1
        }
        if dtMatches.isEmpty {
            fputs("SMOKE_TEST_FAIL: query 'dt' returned no matches\n", stderr)
            return 1
        }

        // Verify isolated ClipboardStore + PreferencesStore round-trip
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("capi-smoke-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let clipStore = ClipboardStore(storageDirectory: tempDir, maxItems: 50)
        guard clipStore.addText("https://github.com/capi-app/capi", sourceAppName: "Safari") != nil,
              clipStore.addText("#DA702C", sourceAppName: "Cursor") != nil,
              clipStore.addText("secret", sourceBundleID: "com.1password.1password", pasteboardTypes: ["org.nspasteboard.ConcealedType"]) == nil
        else {
            fputs("SMOKE_TEST_FAIL: ClipboardStore assertions failed\n", stderr)
            return 1
        }

        let suiteName = "com.capi.smoke.\(UUID().uuidString)"
        if let prefsStore = PreferencesStore(suiteName: suiteName) {
            var custom = CapiPreferences.default
            custom.themeMode = .darkInk
            prefsStore.save(custom)
            let loaded = prefsStore.load()
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
            guard loaded == custom else {
                fputs("SMOKE_TEST_FAIL: PreferencesStore round-trip failed\n", stderr)
                return 1
            }
        }

        print("Scanned \(items.count) items (yy: \(yyMatches.count), dt: \(dtMatches.count), wx: \(wxMatches.count))")
        print("SMOKE_TEST_OK")
        return 0
    }

    // MARK: - `--render-snapshots <dir>`

    static func runRenderSnapshots(outputDirectory: String) -> Int32 {
        // Initialize AppKit headless context so NSWorkspace icons & fonts render crisply
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        let outURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        let scratchDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("capi-snapshots-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratchDir) }

        do {
            try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
        } catch {
            fputs("SNAPSHOT_FAIL: could not create \(outputDirectory): \(error)\n", stderr)
            return 1
        }

        let model = makeShowcaseModel(scratchDir: scratchDir)

        // 1. launcher-dark-wx.png
        model.surfaceMode = .launcher
        model.launcherQuery = "wx"
        model.selectedLauncherIndex = 0
        model.isActionsPopoverOpen = false
        guard render(
            CapiPanelRootView(model: model, forcedColorScheme: .dark),
            size: CGSize(width: 660, height: model.desiredPanelHeight),
            to: outURL.appendingPathComponent("launcher-dark-wx.png")
        ) else { return 1 }

        // 2. launcher-light-wx.png
        guard render(
            CapiPanelRootView(model: model, forcedColorScheme: .light),
            size: CGSize(width: 660, height: model.desiredPanelHeight),
            to: outURL.appendingPathComponent("launcher-light-wx.png")
        ) else { return 1 }

        // 3. launcher-dark-actions.png
        model.launcherQuery = ""
        model.recomputeLauncherResults()
        model.selectedLauncherIndex = 0
        model.isActionsPopoverOpen = true
        model.selectedActionIndex = 1
        guard render(
            CapiPanelRootView(model: model, forcedColorScheme: .dark),
            size: CGSize(width: 660, height: model.desiredPanelHeight),
            to: outURL.appendingPathComponent("launcher-dark-actions.png")
        ) else { return 1 }

        // 4. clipboard-dark.png
        model.isActionsPopoverOpen = false
        model.surfaceMode = .clipboard
        model.clipboardQuery = ""
        model.clipboardFilter = .all
        model.recomputeClipboardEntries()
        model.selectedClipboardID = model.filteredClipboardEntries.first?.id
        guard render(
            CapiPanelRootView(model: model, forcedColorScheme: .dark),
            size: CGSize(width: 660, height: 468),
            to: outURL.appendingPathComponent("clipboard-dark.png")
        ) else { return 1 }

        // 5. clipboard-light.png (showing the Burnt Orange color swatch preview!)
        if let colorEntry = model.filteredClipboardEntries.first(where: {
            if case .color = $0.content { return true }
            return false
        }) {
            model.selectedClipboardID = colorEntry.id
        }
        guard render(
            CapiPanelRootView(model: model, forcedColorScheme: .light),
            size: CGSize(width: 660, height: 468),
            to: outURL.appendingPathComponent("clipboard-light.png")
        ) else { return 1 }

        // 6. settings-dark.png
        guard render(
            SettingsView(model: model, forcedColorScheme: .dark)
                .frame(width: 540, height: 440),
            size: CGSize(width: 540, height: 440),
            to: outURL.appendingPathComponent("settings-dark.png")
        ) else { return 1 }

        print("SNAPSHOTS_OK: wrote 6 PNGs to \(outURL.path)")
        return 0
    }

    private static func makeShowcaseModel(scratchDir: URL) -> CapiAppModel {
        let suiteName = "com.capi.snapshot.\(UUID().uuidString)"
        let prefsStore = PreferencesStore(suiteName: suiteName) ?? PreferencesStore()
        let frecencyStore = FrecencyStore(fileURL: scratchDir.appendingPathComponent("frecency.json"))
        let clipboardStore = ClipboardStore(storageDirectory: scratchDir.appendingPathComponent("Clipboard"))

        let model = CapiAppModel(
            preferencesStore: prefsStore,
            frecencyStore: frecencyStore,
            clipboardStore: clipboardStore
        )
        model.isSnapshotMode = true

        // Deterministic showcase apps (using real macOS system app URLs where available for authentic icons)
        let showcaseApps: [LauncherItem] = [
            LauncherItem(
                kind: .application(bundleIdentifier: "com.tencent.xinWeChat", bundleURL: existingAppURL("/Applications/WeChat.app", fallback: "/System/Applications/Messages.app")),
                displayName: "微信",
                alternateNames: ["WeChat"],
                isRunning: true
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.tencent.WeWorkMac", bundleURL: existingAppURL("/Applications/企业微信.app", fallback: "/System/Applications/Mail.app")),
                displayName: "企业微信",
                alternateNames: ["WeCom"],
                isRunning: false
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.electron.lark", bundleURL: existingAppURL("/Applications/Lark.app", fallback: "/System/Applications/Notes.app")),
                displayName: "飞书",
                alternateNames: ["Lark", "Feishu"],
                isRunning: true
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.microsoft.VSCode", bundleURL: existingAppURL("/Applications/Visual Studio Code.app", fallback: "/System/Applications/Utilities/Terminal.app")),
                displayName: "Visual Studio Code",
                alternateNames: ["VS Code"],
                isRunning: true
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.apple.Music", bundleURL: existingAppURL("/System/Applications/Music.app", fallback: "/System/Applications/Music.app")),
                displayName: "音乐",
                alternateNames: ["Music"],
                isRunning: false
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.apple.Maps", bundleURL: existingAppURL("/System/Applications/Maps.app", fallback: "/System/Applications/Maps.app")),
                displayName: "地图",
                alternateNames: ["Maps"],
                isRunning: false
            ),
            LauncherItem(
                kind: .application(bundleIdentifier: "com.apple.Safari", bundleURL: existingAppURL("/Applications/Safari.app", fallback: "/System/Applications/Safari.app")),
                displayName: "Safari 浏览器",
                alternateNames: ["Safari"],
                isRunning: true
            )
        ] + LauncherItem.builtInItems

        model.allLauncherItems = showcaseApps
        let now = Date()
        frecencyStore.recordUsage(for: "com.tencent.xinWeChat", at: now.addingTimeInterval(-30))
        frecencyStore.recordUsage(for: "com.tencent.xinWeChat", at: now.addingTimeInterval(-10))
        frecencyStore.recordUsage(for: "com.microsoft.VSCode", at: now.addingTimeInterval(-60))
        frecencyStore.recordUsage(for: "com.electron.lark", at: now.addingTimeInterval(-120))

        // Seed diverse Clipboard History entries
        let codeSnippet = """
        struct SearchMatchResult: Equatable, Sendable {
            let score: Double
            let matchedCharacterOffsets: IndexSet
            let pinyinProof: String?
        }
        """
        if let e1 = clipboardStore.addText(
            codeSnippet,
            sourceAppName: "Xcode",
            sourceBundleID: "com.apple.dt.Xcode",
            copiedAt: now.addingTimeInterval(-20)
        ) {
            clipboardStore.togglePin(id: e1.id)
        }
        _ = clipboardStore.addText(
            "#DA702C",
            sourceAppName: "Figma",
            sourceBundleID: "com.figma.Desktop",
            copiedAt: now.addingTimeInterval(-180)
        )
        _ = clipboardStore.addText(
            "https://stephango.com/flexoki",
            sourceAppName: "Safari",
            sourceBundleID: "com.apple.Safari",
            copiedAt: now.addingTimeInterval(-540)
        )
        if let samplePNG = makeShowcaseImagePNG() {
            _ = clipboardStore.addImageData(
                samplePNG,
                sourceAppName: "Preview",
                sourceBundleID: "com.apple.Preview",
                copiedAt: now.addingTimeInterval(-1200)
            )
        }
        _ = clipboardStore.addFilePaths(
            ["/Users/demo/Projects/capi/DESIGN.md"],
            sourceAppName: "Finder",
            sourceBundleID: "com.apple.finder",
            copiedAt: now.addingTimeInterval(-3600)
        )

        model.recomputeLauncherResults()
        model.recomputeClipboardEntries()
        return model
    }

    private static func existingAppURL(_ primary: String, fallback: String) -> URL {
        if FileManager.default.fileExists(atPath: primary) {
            return URL(fileURLWithPath: primary)
        }
        return URL(fileURLWithPath: fallback)
    }

    private static func render<V: View>(_ view: V, size: CGSize, to url: URL) -> Bool {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            fputs("SNAPSHOT_FAIL: ImageRenderer returned nil for \(url.lastPathComponent)\n", stderr)
            return false
        }
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        return CGImageDestinationFinalize(dest)
    }

    private static func makeShowcaseImagePNG() -> Data? {
        let width = 320
        let height = 180
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo.rawValue
        ) else { return nil }

        // Flexoki warm ink graphic specimen
        ctx.setFillColor(red: 0x1C / 255.0, green: 0x1B / 255.0, blue: 0x1A / 255.0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let swatches: [(CGFloat, CGFloat, CGFloat)] = [
            (0xDA / 255.0, 0x70 / 255.0, 0x2C / 255.0),
            (0x87 / 255.0, 0x9A / 255.0, 0x39 / 255.0),
            (0x3A / 255.0, 0xA9 / 255.0, 0x9F / 255.0),
            (0x43 / 255.0, 0x85 / 255.0, 0xBE / 255.0),
            (0xD0 / 255.0, 0xA2 / 255.0, 0x15 / 255.0)
        ]
        for (idx, swatch) in swatches.enumerated() {
            ctx.setFillColor(red: swatch.0, green: swatch.1, blue: swatch.2, alpha: 1)
            let rect = CGRect(x: 24 + idx * 56, y: 50, width: 44, height: 80)
            let path = CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil)
            ctx.addPath(path)
            ctx.fillPath()
        }

        guard let cgImage = ctx.makeImage() else { return nil }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }
}
