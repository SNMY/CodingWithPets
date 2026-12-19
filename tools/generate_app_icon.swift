import Foundation

@main
enum GenerateAppIconCLI {
    static func main() {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let speciesArg = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "tiger"
        let styleArg = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "dark"
        let species = PetSpecies(rawValue: speciesArg) ?? .tiger
        let isLight = (styleArg.lowercased() == "light")

        let spec = AppIconSpec(
            species: species,
            isLightKeycap: isLight,
            accentTone: .emerald,
            showCrown: true
        )

        let icnsURL = repoRoot.appendingPathComponent("assets/AppIcon.icns")
        let previewURL = repoRoot.appendingPathComponent("assets/app_icon_preview.png")

        do {
            try AppIconManager.shared.exportBuildTimeAssets(spec: spec, icnsURL: icnsURL, previewPNGURL: previewURL)
            print("✓ Pure-code CNC Keycap AppIcon generated (\(spec.signature)): \(icnsURL.path)")
        } catch {
            fputs("❌ AppIcon generation failed: \(error)\n", stderr)
            exit(1)
        }
    }
}
