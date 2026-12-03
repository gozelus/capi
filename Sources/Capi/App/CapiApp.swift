import AppKit
import Foundation

@main
@MainActor
struct CapiMain {
    static func main() {
        let args = CommandLine.arguments

        if args.contains("--smoke-test") {
            let code = HeadlessRunner.runSmokeTest()
            exit(code)
        }

        if let flagIdx = args.firstIndex(of: "--render-snapshots") {
            let outDir: String
            if args.indices.contains(flagIdx + 1) {
                outDir = args[flagIdx + 1]
            } else {
                outDir = ".private/snapshots"
            }
            let code = HeadlessRunner.runRenderSnapshots(outputDirectory: outDir)
            exit(code)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
