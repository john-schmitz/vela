---
name: verify-vela
description: Verify Vela's macOS menu-bar launcher and window-management UI after changes to launcher search, file search, window commands, settings, or deeplinks.
---

# Verify Vela

Use this skill to verify Vela through its isolated preview app and real `vela://` URLs. Run commands from the repository root in a logged-in macOS graphical session.

## Launch

The helper builds `dist/Vela.app`, copies it to a run-specific preview bundle, and launches that copy with an isolated config file. The preview flag bypasses Accessibility onboarding and hotkey registration. The drive step still uses Vela's public deeplink route.

Run this whole block in one shell so the run ID and cleanup trap stay active:

```sh
set -euo pipefail
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)-$$"
RUN_DIR="$PWD/.artifacts/verify-vela/$RUN_ID"
HELPER=".agents/skills/verify-vela/scripts/verify.sh"
mkdir -p "$RUN_DIR"
cleanup() {
  "$HELPER" cleanup "$RUN_ID" >>"$RUN_DIR/session.log" 2>&1 || true
}
trap cleanup EXIT
"$HELPER" launch "$RUN_ID" 2>&1 | tee "$RUN_DIR/session.log"
"$HELPER" doctor "$RUN_ID" 2>&1 | tee -a "$RUN_DIR/session.log"
"$HELPER" drive "$RUN_ID" '2%2B2' calculator 2>&1 | tee -a "$RUN_DIR/session.log"
"$HELPER" cleanup "$RUN_ID" 2>&1 | tee -a "$RUN_DIR/session.log"
trap - EXIT
test -s "$RUN_DIR/calculator.png"
test ! -e "$RUN_DIR/scratch"
```

`READY` with a PID means the preview process started. The helper refuses a second active run and does not launch or target `/Applications/Vela.app`.

## Doctor

The run block calls `"$HELPER" doctor "$RUN_ID"` after launch. This check is read-only. It confirms the recorded process belongs to this run's preview path. It verifies the bundle identifier and code signature, compares the executable hash with its launch-time value, and validates the isolated config. Vela needs no network auth or listening port.

If Doctor fails, the block skips the drive and its exit trap cleans up the run.

## Drive

The run block calls `"$HELPER" drive "$RUN_ID" '2%2B2' calculator`. The helper records the `open -a ... vela://launcher?...` action and waits for the `VelaVerify` panel at 680×420. It then captures `.artifacts/verify-vela/$RUN_ID/calculator.png`. Read [the feature map](./features/README.md) before choosing another scenario. The helper drives deeplinks only. It does not claim coverage of the keyboard shortcut or command submission.

Vela leaves an open launcher unchanged when it receives another launcher deeplink. Before any drive after the first in the same run, the helper stops the recorded preview, starts a fresh preview with the same isolated bundle and config, and runs Doctor again. Each drive captures the requested query with a unique `CAPTURE_NAME`, and the transcript records the new PID.

## Evidence

Keep the run transcript and screenshot together under `.artifacts/verify-vela/$RUN_ID/`. The transcript shows the action, process identity, observed panel bounds, and capture result. The screenshot shows the resulting UI. The selected calculator query is local and read-only, so it has no persistent side effect to check. For actions that change a window, config, clipboard, or system state, verify that side effect through a separate read-only observation. Restore only the disposable state created for the run.

The smoke script `make smoke` covers additional UI states, but it deletes and recreates `dist/verify` and `dist/VelaPreview.app` and rebuilds `dist/Vela.app`. Preserve those paths before running it if they contain artifacts you need.

## Cleanup

The run block calls `"$HELPER" cleanup "$RUN_ID"` after the capture. Cleanup sends `TERM` only to the recorded PID after confirming its executable path, unregisters this run's preview bundle, removes its isolated app/config/probe, and releases the single-run lock. It leaves the transcript and screenshots intact. The exit trap also cleans up after a failed iteration.

## Helpers

- `.agents/skills/verify-vela/scripts/verify.sh` is executable. Its supported commands are `launch RUN_ID`, `doctor RUN_ID`, `drive RUN_ID URL_QUERY CAPTURE_NAME`, and `cleanup RUN_ID`. The invocations above are the run recipe.
- Each run uses a unique ID. Do not start another run while the active-run lock exists. If a run is interrupted, use its ID with `cleanup` before starting another.
- `make app` writes a release build cache under `.build`. The helper restores any pre-existing `dist/Vela.app` after copying it into the isolated run directory.
- Use a unique `CAPTURE_NAME` for each drive. The first drive uses the launched preview; later drives restart that run's preview first so an already-open launcher does not keep the previous query.
