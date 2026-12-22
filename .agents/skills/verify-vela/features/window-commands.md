# Manage windows

Vela moves, resizes, and restores the focused window with built-in or custom commands.

## Sub-features

- `command-selection` searches and selects a window command.
- `argument-entry` validates dimensions for Resize Window and coordinates for Move Window.
- `geometry-change` applies a command to the focused window.
- `restore` returns the window to its previous frame.
- `half-repeat` cycles sizes or displays according to the selected repeat mode.

## How to get to it (user POV)

- Press `⌥Space` or the configured shortcut, type a command, and press Return.
- Open a `vela://run?command=...` deeplink for a command ID.
- Use `vela://resize?...` or `vela://move?...` for explicit dimensions or coordinates.

## Driving it with Vela Verify helper

Preconditions:

- For command rows, launch the preview and run `"$HELPER" doctor "$RUN_ID"`.
- To execute a geometry change, use a disposable window and a Vela build with Accessibility permission. The preview used by the helper bypasses Accessibility checks but does not permit real window movement.

- **Find a command.** Run `"$HELPER" drive "$RUN_ID" left command-row`. `Left Half` appears in the launcher results.
- **Check the argument screen.** Open a regular Vela build with `--ui-test --ui-test-argument resize-window` and confirm the Resize Window… prompt appears. This flag is a layout fixture, not proof of typed user input.
- **Execute a command.** On a disposable target window, open `vela://run?command=left-half`. Read the target's frame before and after to confirm it occupies the left half of the visible display.
- **Check restore.** Open `vela://run?command=restore` and confirm the target returns to its recorded previous frame.

## Gotchas

- Real window movement requires Accessibility permission and can affect the focused window.
- `--ui-test-argument` seeds the argument screen. It does not test user typing or submission.
- Capture and compare the target window frame before and after execution. A visible success HUD alone does not prove the geometry changed.
- Restore history is in memory and resets when Vela quits.
