import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import VelaCore

private struct DesignLabFailure: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

private struct RenderedVariant {
    let variant: DesignLabVariant
    let slug: String
    let fileURL: URL
}

private struct ContactSheetCapture {
    let rendered: RenderedVariant
    let image: NSImage
    let pixelWidth: Int
    let pixelHeight: Int
}

private final class DesignLabBackdropWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class DesignLabBackdropView: NSView {
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let gradient = NSGradient(
            starting: NSColor(srgbRed: 0.11, green: 0.12, blue: 0.16, alpha: 1),
            ending: NSColor(srgbRed: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        )
        gradient?.draw(in: bounds, angle: -90)
    }
}

@MainActor
final class DesignLabController {
    private let inputURL: URL
    private let workURL: URL
    private let outputURL: URL
    private let fileManager = FileManager.default
    private var panel: LauncherPanelController?
    private var backdrop: NSWindow?

    init(inputURL: URL, workURL: URL, outputURL: URL) {
        self.inputURL = inputURL
        self.workURL = workURL
        self.outputURL = outputURL
    }

    func run() async -> Int32 {
        do {
            try prepareDirectories()
        } catch {
            let message = "Couldn't prepare output directories: \(error.localizedDescription)"
            print("design-lab: \(message)")
            writeDone(error: message)
            return 2
        }

        guard let data = try? Data(contentsOf: inputURL) else {
            let message = "Couldn't read variant file at \(inputURL.path)."
            let line = "warning: \(message)"
            print("design-lab: \(line)")
            writeReport([line, "error: \(message)"])
            writeDone(error: message)
            return 2
        }
        let decoded = DesignLabPlanCodec.decode(data)
        guard let plan = decoded.plan else {
            for warning in decoded.warnings {
                print("design-lab: warning: \(warningLine(warning))")
            }
            var lines = decoded.warnings.map { "warning: \(warningLine($0))" }
            let message = decoded.warnings.isEmpty
                ? "Variant file couldn't be decoded."
                : decoded.warnings.map(warningLine).joined(separator: "; ")
            lines.append("error: \(message)")
            writeReport(lines)
            writeDone(error: message)
            return 2
        }

        createBackdrop()
        let panel = LauncherPanelController(send: { _ in }, recheck: {})
        self.panel = panel
        var rendered: [RenderedVariant] = []
        var usedSlugs: Set<String> = []
        var reportLines: [String] = []

        for (index, variant) in plan.variants.enumerated() {
            panel.present(
                DesignLabScenes.view(for: variant.scene),
                warningCount: variant.warnings.count,
                design: variant.design
            )
            CATransaction.flush()
            await settle()
            let slug = uniqueSlug(for: variant.name, index: index, used: &usedSlugs)
            let ready = readyContents(index: index, slug: slug, variant: variant, panel: panel)
            do {
                try writeAtomically(Data(ready.utf8), to: workURL.appendingPathComponent("ready"))
                try await waitForAck(index: index)
            } catch {
                return fail(error.localizedDescription, reportLines: reportLines)
            }
            let pngURL = outputURL.appendingPathComponent("\(slug).png")
            guard let attributes = try? fileManager.attributesOfItem(atPath: pngURL.path),
                  let fileSize = attributes[.size] as? NSNumber,
                  fileSize.intValue > 0 else {
                return fail("Capture \(slug).png is missing or empty.", reportLines: reportLines)
            }
            let record = RenderedVariant(variant: variant, slug: slug, fileURL: pngURL)
            rendered.append(record)
            reportLines.append(reportLine(for: record))
            for warning in variant.warnings {
                reportLines.append("  warning: \(warningLine(warning))")
            }
        }

        do {
            try makeContactSheet(rendered)
            try writeManifest(rendered, planWarnings: decoded.warnings)
        } catch {
            return fail("Couldn't write lab outputs: \(error.localizedDescription)", reportLines: reportLines)
        }
        for warning in decoded.warnings {
            reportLines.append("warning: \(warningLine(warning))")
        }
        writeReport(reportLines)
        try? writeAtomically(Data("ok\n".utf8), to: workURL.appendingPathComponent("done"))
        panel.dismiss()
        self.panel = nil
        closeBackdrop()
        return 0
    }

    private func prepareDirectories() throws {
        try fileManager.createDirectory(at: workURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outputURL, withIntermediateDirectories: true)
        for name in ["ready", "ack", "done"] {
            try? fileManager.removeItem(at: workURL.appendingPathComponent(name))
        }
    }

    private func readyContents(
        index: Int,
        slug: String,
        variant: DesignLabVariant,
        panel: LauncherPanelController
    ) -> String {
        let width = formatNumber(variant.design.panel.width)
        let height = formatNumber(variant.design.panel.height)
        return [
            "index=\(index)",
            "slug=\(slug)",
            "window=\(panel.windowNumber)",
            "width=\(width)",
            "height=\(height)"
        ].joined(separator: "\n") + "\n"
    }

    private func settle() async {
        await Task.yield()
        try? await Task.sleep(nanoseconds: 250_000_000)
    }

    private func waitForAck(index: Int) async throws {
        let ackURL = workURL.appendingPathComponent("ack")
        let deadline = Date().addingTimeInterval(18)
        while Date() < deadline {
            if let data = try? Data(contentsOf: ackURL),
               let text = String(data: data, encoding: .utf8),
               parseIndex(text) == index {
                try? fileManager.removeItem(at: ackURL)
                return
            }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        throw DesignLabFailure(message: "Timed out waiting for capture acknowledgement for variant \(index).")
    }

    private func parseIndex(_ text: String) -> Int? {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
            let value = String(parts[1]).trimmingCharacters(in: .whitespaces)
            if key == "index" {
                return Int(value)
            }
        }
        return nil
    }

    private func slugify(_ name: String, index: Int) -> String {
        var slug = ""
        var lastWasDash = false
        for scalar in name.lowercased().unicodeScalars {
            let isDigit = scalar.value >= 48 && scalar.value <= 57
            let isLetter = scalar.value >= 97 && scalar.value <= 122
            if isDigit || isLetter {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash {
                slug.append("-")
                lastWasDash = true
            }
        }
        while slug.hasPrefix("-") {
            slug.removeFirst()
        }
        while slug.hasSuffix("-") {
            slug.removeLast()
        }
        if slug.count > 48 {
            slug = String(slug.prefix(48))
            while slug.hasSuffix("-") {
                slug.removeLast()
            }
        }
        if slug.isEmpty {
            slug = "variant-\(index + 1)"
        }
        return slug
    }

    private func uniqueSlug(for name: String, index: Int, used: inout Set<String>) -> String {
        let base = slugify(name, index: index)
        var candidate = base
        var suffix = 2
        while used.contains(candidate) {
            let tag = "-\(suffix)"
            var stem = String(base.prefix(max(0, 48 - tag.count)))
            while stem.hasSuffix("-") {
                stem.removeLast()
            }
            candidate = (stem.isEmpty ? "variant-\(index + 1)" : stem) + tag
            suffix += 1
        }
        used.insert(candidate)
        return candidate
    }

    private func formatNumber(_ value: CGFloat) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(Double(value))
    }

    private func warningLine(_ warning: ConfigWarning) -> String {
        if warning.path.isEmpty { return warning.message }
        return "\(warning.path): \(warning.message)"
    }

    private func reportLine(for item: RenderedVariant) -> String {
        let design = item.variant.design
        let size = "\(formatNumber(design.panel.width))x\(formatNumber(design.panel.height))"
        return "\(item.variant.name): \(item.slug).png \(size) \(item.variant.scene.rawValue) warnings=\(item.variant.warnings.count)"
    }

    private func writeAtomically(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }

    private func writeReport(_ lines: [String]) {
        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        try? writeAtomically(Data(text.utf8), to: workURL.appendingPathComponent("report.txt"))
    }

    private func writeDone(error message: String) {
        let singleLine = message.replacingOccurrences(of: "\n", with: " ")
        try? writeAtomically(Data("error: \(singleLine)\n".utf8), to: workURL.appendingPathComponent("done"))
    }

    @discardableResult
    private func fail(_ message: String, reportLines: [String]) -> Int32 {
        writeReport(reportLines + ["error: \(message)"])
        writeDone(error: message)
        panel?.dismiss()
        panel = nil
        closeBackdrop()
        return 1
    }

    // MARK: - Backdrop

    private func createBackdrop() {
        guard let screen = ScreenGeometry.screenForPointer() ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.frame
        let window = DesignLabBackdropWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .normal
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = DesignLabBackdropView(frame: NSRect(origin: .zero, size: frame.size))
        window.orderFrontRegardless()
        backdrop = window
    }

    private func closeBackdrop() {
        backdrop?.orderOut(nil)
        backdrop?.close()
        backdrop = nil
    }

    // MARK: - Contact sheet

    private func loadCapture(_ rendered: RenderedVariant) throws -> ContactSheetCapture {
        let data = try Data(contentsOf: rendered.fileURL)
        guard let rep = NSBitmapImageRep(data: data) else {
            throw DesignLabFailure(message: "Couldn't decode \(rendered.slug).png.")
        }
        let pixelWidth = rep.pixelsWide
        let pixelHeight = rep.pixelsHigh
        guard pixelWidth > 0, pixelHeight > 0 else {
            throw DesignLabFailure(message: "\(rendered.slug).png has no pixels.")
        }
        let image = NSImage(size: NSSize(width: pixelWidth, height: pixelHeight))
        image.addRepresentation(rep)
        return ContactSheetCapture(
            rendered: rendered,
            image: image,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight
        )
    }

    private func makeContactSheet(_ rendered: [RenderedVariant]) throws {
        let captures = try rendered.map(loadCapture)
        let count = captures.count
        guard count > 0 else {
            throw DesignLabFailure(message: "No captured variants to compose.")
        }
        let columns = min(3, count)
        let rows = (count + columns - 1) / columns
        let margin: CGFloat = 32
        let gap: CGFloat = 24
        let labelBlock: CGFloat = 48
        let maxContentWidth: CGFloat = 520
        let maxContentHeight: CGFloat = 360
        let maxPixelWidth = CGFloat(captures.map(\.pixelWidth).max() ?? 1)
        let maxPixelHeight = CGFloat(captures.map(\.pixelHeight).max() ?? 1)
        let scale = min(1, maxContentWidth / maxPixelWidth, maxContentHeight / maxPixelHeight)
        let cellWidth = ceil(maxPixelWidth * scale)
        let cellHeight = ceil(maxPixelHeight * scale)
        let sheetWidth = Int(ceil(
            margin * 2 + CGFloat(columns) * cellWidth + CGFloat(max(0, columns - 1)) * gap
        ))
        let sheetHeight = Int(ceil(
            margin * 2 + CGFloat(rows) * (cellHeight + labelBlock) + CGFloat(max(0, rows - 1)) * gap
        ))
        guard sheetWidth > 0, sheetHeight > 0,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: sheetWidth,
                pixelsHigh: sheetHeight,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
              ),
              let graphicsContext = NSGraphicsContext(bitmapImageRep: rep) else {
            throw DesignLabFailure(message: "Couldn't allocate the contact sheet canvas.")
        }
        rep.size = NSSize(width: sheetWidth, height: sheetHeight)
        let canvasWidth = CGFloat(sheetWidth)
        let canvasHeight = CGFloat(sheetHeight)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        graphicsContext.imageInterpolation = .high
        NSColor(srgbRed: 0.07, green: 0.075, blue: 0.10, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight).fill()

        let nameFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
        let detailFont = NSFont.systemFont(ofSize: 11, weight: .regular)
        let nameAttributes: [NSAttributedString.Key: Any] = [
            .font: nameFont,
            .foregroundColor: NSColor(white: 0.95, alpha: 1)
        ]
        let detailAttributes: [NSAttributedString.Key: Any] = [
            .font: detailFont,
            .foregroundColor: NSColor(white: 0.64, alpha: 1)
        ]

        for (offset, capture) in captures.enumerated() {
            let column = offset % columns
            let row = offset / columns
            let cellX = margin + CGFloat(column) * (cellWidth + gap)
            let cellTop = margin + CGFloat(row) * (cellHeight + labelBlock + gap)
            let imageWidth = CGFloat(capture.pixelWidth) * scale
            let imageHeight = CGFloat(capture.pixelHeight) * scale
            let imageX = cellX + (cellWidth - imageWidth) / 2
            let imageY = canvasHeight - cellTop - imageHeight
            capture.image.draw(
                in: NSRect(x: imageX, y: imageY, width: imageWidth, height: imageHeight),
                from: .zero,
                operation: .sourceOver,
                fraction: 1
            )

            let labelTop = cellTop + cellHeight + 8
            let labelX = cellX + 2
            let name = capture.rendered.variant.name as NSString
            let nameSize = name.size(withAttributes: nameAttributes)
            let nameY = canvasHeight - labelTop - nameSize.height
            name.draw(at: NSPoint(x: labelX, y: nameY), withAttributes: nameAttributes)

            let design = capture.rendered.variant.design
            let detailText = "\(formatNumber(design.panel.width))×\(formatNumber(design.panel.height)) · \(capture.rendered.variant.scene.rawValue) · \(capture.rendered.variant.warnings.count) warnings"
            let detail = detailText as NSString
            let detailSize = detail.size(withAttributes: detailAttributes)
            let detailY = nameY - detailSize.height - 2
            detail.draw(at: NSPoint(x: labelX, y: detailY), withAttributes: detailAttributes)
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw DesignLabFailure(message: "Couldn't encode the contact sheet.")
        }
        try writeAtomically(pngData, to: outputURL.appendingPathComponent("contact-sheet.png"))
    }

    // MARK: - Manifest

    private func writeManifest(_ rendered: [RenderedVariant], planWarnings: [ConfigWarning]) throws {
        let variants: [[String: Any]] = rendered.map { item in
            let design = item.variant.design
            return [
                "file": "\(item.slug).png",
                "height": jsonNumber(design.panel.height),
                "name": item.variant.name,
                "scene": item.variant.scene.rawValue,
                "width": jsonNumber(design.panel.width),
                "warnings": item.variant.warnings.map(warningObject)
            ]
        }
        let manifest: [String: Any] = [
            "contactSheet": "contact-sheet.png",
            "variants": variants,
            "warnings": planWarnings.map(warningObject)
        ]
        let data = try JSONSerialization.data(
            withJSONObject: manifest,
            options: [.prettyPrinted, .sortedKeys]
        )
        var output = data
        output.append(0x0A)
        try writeAtomically(output, to: outputURL.appendingPathComponent("manifest.json"))
    }

    private func warningObject(_ warning: ConfigWarning) -> [String: Any] {
        ["path": warning.path, "message": warning.message]
    }

    private func jsonNumber(_ value: CGFloat) -> Any {
        if value.rounded() == value {
            return Int(value)
        }
        return Double(value)
    }
}
