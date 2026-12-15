import Foundation

/// Pure target-selection rule for the case where Vela itself is frontmost.
public enum FocusFallbackPolicy {
    /// Returns the external app to act on when Vela is frontmost with no visible window of its own.
    /// A visible launcher, onboarding panel, or Settings window keeps the strict "Vela is frontmost"
    /// answer, so Vela never acts on a background app while its own window is in front.
    public static func fallbackPID(
        frontmost: pid_t?,
        selfPID: pid_t,
        lastExternal: pid_t?,
        hasVisibleOwnWindow: Bool
    ) -> pid_t? {
        guard frontmost == selfPID, !hasVisibleOwnWindow, let lastExternal else { return nil }
        guard lastExternal != selfPID else { return nil }
        return lastExternal
    }
}
