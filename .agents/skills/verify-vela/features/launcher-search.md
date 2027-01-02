# Search the launcher

Vela searches window commands, installed apps, System Settings panes, calculations, system actions, and web search from one launcher field.

## Sub-features

- `command-row` finds built-in and custom window commands.
- `application-row` finds installed apps and Finder.
- `calculator-row` evaluates supported arithmetic and pins the result first.
- `setting-row` finds installed System Settings panes.
- `web-row` offers a web search when no local result matches.
- `system-action-row` offers supported lock, shutdown, and restart actions.

## How to get to it (user POV)

- Press `⌥Space` or the configured launcher shortcut, then type a query.
- Open a prefilled `vela://launcher?query=...` link.

## Driving it with Vela Verify helper

Preconditions:

- The run-specific preview is launched and `"$HELPER" doctor "$RUN_ID"` passes.
- Use a unique capture name for each query in this run.

- **Window command.** Run `"$HELPER" drive "$RUN_ID" left command-row`. The launcher results include `Left Half`.
- **Calculator.** Run `"$HELPER" drive "$RUN_ID" '2%2B2' calculator-row`. The top result shows `4`.
- **System Settings.** Run `"$HELPER" drive "$RUN_ID" wifi setting-row`. The results include the Wi‑Fi setting when that pane is installed.
- **Web fallback.** Run `"$HELPER" drive "$RUN_ID" zzzqverify web-row`. The results include file search and web search when no local result matches.
- **Application.** Run `"$HELPER" drive "$RUN_ID" safari application-row` on a Mac with Safari installed. The results include Safari.
- **Lock action.** Run `"$HELPER" drive "$RUN_ID" lock lock-row`. The results include Lock. Do not submit it during this display-only check.

## Gotchas

- The helper opens the public deeplink route. It does not exercise the keyboard shortcut or press Return on a result.
- App and settings rows vary with the installed software and macOS version.
- A Lock, Shut Down, or Restart row is not proof that the action was executed. Executing system actions requires separate authorization and confirmation.
