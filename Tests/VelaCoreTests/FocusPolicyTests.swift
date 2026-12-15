import Foundation
import Testing
import VelaCore

@Suite("Focus fallback policy")
struct FocusPolicyTests {
    private let selfPID: pid_t = 900
    private let externalPID: pid_t = 501

    @Test func windowlessVelaFallsBackToLastExternalApp() {
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: selfPID,
            selfPID: selfPID,
            lastExternal: externalPID,
            hasVisibleOwnWindow: false
        ) == externalPID)
    }

    @Test func visibleVelaWindowNeverFallsBack() {
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: selfPID,
            selfPID: selfPID,
            lastExternal: externalPID,
            hasVisibleOwnWindow: true
        ) == nil)
    }

    @Test func backgroundLinkOrMissingFactsNeverFallBack() {
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: externalPID,
            selfPID: selfPID,
            lastExternal: externalPID,
            hasVisibleOwnWindow: false
        ) == nil)
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: nil,
            selfPID: selfPID,
            lastExternal: externalPID,
            hasVisibleOwnWindow: false
        ) == nil)
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: selfPID,
            selfPID: selfPID,
            lastExternal: nil,
            hasVisibleOwnWindow: false
        ) == nil)
        #expect(FocusFallbackPolicy.fallbackPID(
            frontmost: selfPID,
            selfPID: selfPID,
            lastExternal: selfPID,
            hasVisibleOwnWindow: false
        ) == nil)
    }
}
