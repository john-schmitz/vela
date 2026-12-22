import AppKit
import VelaCore

extension ConfigStore {
    /// Reveals the config file in Finder. UI-layer extension so VelaCore stays AppKit-free.
    public func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }
}
