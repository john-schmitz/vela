# Vela verification map

Read this index before driving Vela, then use the matching feature file. The map tracks the app's macOS menu-bar and launcher behavior. A deeplink preview proves only the entry path it actually exercises.

## Baseline preconditions

- Run on macOS 15 or later in a logged-in graphical session with Swift 6.1 available.
- Run the helper from the repository root. It builds a run-specific preview app and gives it an isolated config file.
- Use one unique `RUN_ID` at a time. The helper locks the run and only drives the preview process it launched.
- The preview's `--ui-test` flag skips Accessibility onboarding and Carbon hotkey registration. It still opens through the public `vela://` route.
- The helper stores proof under `.artifacts/verify-vela/<RUN_ID>/`. Cleanup removes only the `scratch` directory and keeps the transcript and captures.
- `make smoke` deletes and recreates `dist/verify` and `dist/VelaPreview.app`. Keep any artifacts from those paths elsewhere before running it.

## Driving conventions

- Use the exact helper commands in each feature file and inspect the resulting capture.
- The helper opens URLs using `open -a` with the run-specific app path and checks the owner name and panel bounds with `Scripts/window-probe.swift`.
- Vela leaves an open launcher unchanged when it receives another launcher deeplink. Before each drive after the first in the same run, the helper stops the recorded preview and starts a fresh preview with the same isolated bundle and config. Use a unique `CAPTURE_NAME` for every drive.
- Capture the action and resulting UI in the same run transcript. For state-changing actions, add a read-only check of the side effect and restore only run-created state.
- Do not infer keyboard-shortcut, command-submission, system-action, or file-open coverage from a screenshot of a deeplink result.
- If an entry point requires real Accessibility permission or changes a live window or system setting, use a disposable target and report any unmet precondition.

## Features

- [Open the launcher from a prefilled link](./prefilled-launcher-link.md) covers the public launcher deeplink and its query result.
- [Search the launcher](./launcher-search.md) covers command, app, calculator, setting, and web rows.
- [Search home files](./file-search.md) covers the file-search action, result list, and opening a result.
- [Manage windows](./window-commands.md) covers command selection, argument input, and geometry changes.
- [Configure Vela](./settings.md) covers Settings, custom commands, and config reload.
