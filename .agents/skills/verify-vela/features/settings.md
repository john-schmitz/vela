# Configure Vela

Vela Settings lets users change the launcher shortcut and half-repeat behavior, manage custom commands, and reload the local config.

## Sub-features

- `general-settings` changes the launcher shortcut or half-repeat mode.
- `accessibility-settings` reports permission status and opens the macOS Accessibility pane.
- `custom-command-settings` adds, edits, or deletes a custom window command.
- `config-reload` reloads the config file and reports invalid values.

## How to get to it (user POV)

- Choose Settings from the Vela menu bar item.
- Press `⌘,` while Vela is active.
- Edit `~/Library/Application Support/Vela/config.json` and choose Reload Config.

## Driving it with Vela Verify helper

Preconditions:

- Settings changes must use a disposable config, not the user's `~/Library/Application Support/Vela/config.json`.
- The run-specific helper owns an isolated config at `.artifacts/verify-vela/$RUN_ID/scratch/config.json`.

- **Find a Settings pane.** Run `"$HELPER" drive "$RUN_ID" wifi settings-result`. The launcher results include Wi-Fi when available. This verifies search, not opening Settings.
- **Open Settings.** In a regular Vela session, choose the menu bar Settings item or press `⌘,`. Confirm the General, Accessibility, Custom Commands, and Config sections are available.
- **Save a custom command.** Add a uniquely named command in the disposable config, save it in Settings, then read the config file and confirm the command fields persisted.
- **Reload config.** Change the disposable config, choose Reload Config, and confirm the corresponding command or warning appears. Read the file again to confirm reload did not rewrite it unexpectedly.

## Gotchas

- `verify.sh` launches a UI preview and does not expose a UI-driving method for Settings controls.
- Do not edit the real user config or change the launch shortcut during verification.
- Accessibility status and System Settings panes depend on the current machine's permissions and macOS version.
