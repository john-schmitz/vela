# Open the launcher from a prefilled link

Vela accepts a `vela://launcher?query=...` link and opens its launcher with the requested text already entered.

## Sub-features

- `prefilled-query` opens the launcher with the decoded query visible in the search field.
- `launcher-panel` renders the launcher on the display selected by Vela.

## How to get to it (user POV)

- Run `open -g "vela://launcher?query=left"` from Terminal, Shortcuts, or another app that can open URLs.

## Driving it with Vela Verify helper

Preconditions:

- The helper is launched and `doctor "$RUN_ID"` passes.
- The run-specific preview uses an isolated config and is the only active verification run.

- **Open a prefilled query.** Run `"$HELPER" drive "$RUN_ID" left prefilled-left`. The transcript records the `open -a` deeplink action. The `VelaVerify` launcher panel appears at 680×420, and `.artifacts/verify-vela/$RUN_ID/prefilled-left.png` captures the `left` results.
- **Check calculator parsing.** Run `"$HELPER" drive "$RUN_ID" '2%2B2' calculator`. The launcher shows the calculator result for `2+2`, and `calculator.png` captures that state.

## Gotchas

- Encode `+` as `%2B` in the URL query. Otherwise URL parsing treats it as a space.
- This preview does not register a keyboard shortcut. A passing deeplink does not verify `⌥Space` or a custom shortcut.
- Search results depend on the apps and System Settings panes available on the machine.
