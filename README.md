# Vela

Vela is a menu-bar window manager and Spotlight-style launcher for macOS. Press one shortcut, type a window command such as `left half`, an app or file name, or `2+2`, then press Return. Window commands move the focused window. Apps launch. Home files open. Calculations copy their result. It replaces Raycast's window management and basic Spotlight search without an account or extensions.

Vela is a local build. The app build output is `dist/Vela.app`, and `make install` copies it to `/Applications/Vela.app` and adds it as a login item. The separate design playground builds independently as `dist/VelaDesigner.app` with `make designer`.

## Requirements

- macOS 15 or later on Apple silicon.
- Accessibility permission for Vela. Vela uses it to read the focused window and change its size or position.
- A Swift 6.1 toolchain to build from source. See [Development](#development).

## Install and grant access

1. Run `make install` to build Vela, copy it to `/Applications/Vela.app`, and add it as a login item so it opens at login. To try it without installing, run `make app` and open `dist/Vela.app`.
2. Open `/Applications/Vela.app`. Vela appears as a rectangle icon in the menu bar and has no Dock icon.
3. On first launch, Vela opens its setup panel. Click **Open System Settings**, enable **Vela** under **Privacy & Security > Accessibility**, then click **Recheck** in Vela's panel.
4. Press `⌥Space` (Option+Space) to open the launcher.

To stop Vela from opening at login, turn it off under **System Settings > General > Login Items & Extensions**.

When the setup panel says accessibility is on, it closes and returns focus to your previous app. Press the shortcut once more to open the launcher. Vela cannot capture the window you were using while its own setup panel is active.

Vela is signed with an identifier-based designated requirement, `identifier "dev.john.vela"`, so local rebuilds keep the Accessibility grant. After `make install`, quit Vela from the menu bar and open `/Applications/Vela.app` again to use the new build. If Accessibility still reads as off while the switch is on, turn Vela off and on in **System Settings > Privacy & Security > Accessibility**, or remove and re-add it, then relaunch Vela. You can check permission from the Vela menu bar item or in Settings.

## Use the launcher

1. Focus the window you want to move, or the app you want to return to after a calculation.
2. Press `⌥Space` (or your chosen shortcut).
3. Type an app name, file name, calculation, or window command. For example: `safari`, `report`, `2+2`, `left`, `third`, `max`, or `center`.
4. Use `↑` and `↓` to choose a row. Press `Return` or click a row to run it.
5. Press `Escape` to close the launcher and return to the app you were using.

The launcher opens on the display that contains the target window. If no window has focus, it opens on the display with the mouse pointer. With an empty search field, it lists recent window commands and then every window command grouped by category. Once you type, the same list searches applications, System Settings panes, calculations, and window commands together, and adds a row to search home files and folders. Commands that need values, **Resize Window…** and **Move Window…**, open an input step with live validation. Press `Escape` in that step to return to the results.

A short message appears at the bottom of the display after window commands, calculations, and errors. Success messages fade after a second. Errors stay for about three seconds.

## Spotlight search

| You type | What appears | Return does |
| --- | --- | --- |
| `2+2`, `(18*4)/3`, `50%`, `2^10`, `= 5` | Calculator row pinned first, showing the result. | Copies the result to the clipboard, returns focus to your previous app, and shows `Copied <result>`. |
| `safari`, `notes`, `terminal` | Matching applications with their real icons. | Launches the app. |
| `finder` | Finder, with its real icon. | Opens Finder. |
| `shutdown`, `power off`, `restart`, `reboot` | A `System` row for Shut Down or Restart. | Asks for confirmation, then triggers the system action. |
| `lock` | A `System` row for Lock with a lock icon. | Locks the Mac immediately. |
| `wifi`, `bluetooth`, `dark mode`, `dock`, `displays` | Matching macOS System Settings panes, with a gear tile and the `Setting` label. | Opens that pane in System Settings. |
| `report`, `vela`, `invoice` | Matching local rows, followed by one `Search for "<query>" on files` row. | Running that row opens file search for the term; pressing Return on a file result opens it. |
| `left`, `max`, `third`, `restore` | Matching window commands as before. | Runs the window command. |
| `zzzz` when nothing local matches | Two rows: `Search for "zzzz" on files`, then `Search the web for "zzzz"`. | The first opens file search for `zzzz`; the web row opens a Google search in your default browser. |

- **Applications** come from `/Applications`, `/System/Applications`, and `~/Applications`, plus Finder from `/System/Library/CoreServices/Finder.app`. Vela scans them at startup and refreshes the catalog before opening the launcher when it is older than 60 seconds. Vela does not list itself.
- **System actions.** `Shut Down` and `Restart` appear for matching queries such as `shutdown`, `power off`, `restart`, or `reboot`. Pressing Return opens a confirmation alert. Cancel returns focus to your previous app. Confirm sends the action through System Events. `Lock` appears for `lock`, `lock mac`, or `lock computer`, has a lock icon, and locks the Mac immediately without a confirmation alert. The `Lock Screen` System Settings pane is a separate `Setting` row with a gear icon that opens that pane; `lock screen` matches the pane, not the Lock action. The first system action asks for Automation access to System Events; you can change it later in **System Settings > Privacy & Security > Automation**. Vela shows an error and does not act if access is denied.
- **System Settings panes** come from the Settings extensions installed by macOS in `/System/Library/ExtensionKit/Extensions`. Vela searches localized pane titles and aliases. For example, `dark mode` finds Appearance, `wifi` finds Wi‑Fi, and `full disk access` finds Privacy & Security. Pressing Return opens the pane directly through `x-apple.systempreferences`. Vela's own Settings window remains under the menu bar icon or `⌘,` while the launcher is open.
- **Files and folders** are not loaded eagerly in root search. For any query with at least two trimmed characters, one `Search for "<query>" on files` row appears after the local matches. Running it enters file-search mode, which queries the Spotlight metadata index by name, limited to your home folder, and lists up to 40 matching files and folders ranked by name relevance. Typing refines the search, `Escape` returns to the root query with the action row selected, and `Return` opens the selected result in its default app or opens a folder in Finder. Hidden paths, `Library`, `node_modules`, `.git`, and `Pods` are skipped. The search waits 120 ms after the last keystroke.
- **File access permission.** macOS protects `Documents`, `Desktop`, and `Downloads`. The first file search asks for Files-and-Folders access to those three folders. Allow it once and Spotlight results include them. If you decline, file search still covers the rest of your home folder; you can change access later in **System Settings > Privacy & Security > Files and Folders**.
- **Calculator** supports `+`, `-`, `*`, `/`, `^`, parentheses, unary signs, decimals, and postfix `%` as divide by 100. A leading `=` forces calculation mode. Results round to 10 decimal places and trim trailing zeros. There are no functions, constants, unit conversions, or currency conversions.
- **Web search** appears only when no calculator, window command, app, setting, or system action matches and the query has at least one letter or number. It sits below the file-search action row and always uses Google.
- **Ranking** puts the calculator first, then local matches by relevance. For equal scores, window commands come before applications, which come before System Settings panes, which come before system actions. Ties inside each kind keep catalog order for commands and system actions, and name order for apps and settings. Inside file-search mode, rows rank by name relevance, then case-insensitive name, path, and original order.

For example, typing `chr` can surface Chrome, typing `left` still surfaces `Left Half` first, and typing `2+2` shows `4` at the top. Pressing Return on `4` copies `4` and takes you back to the window you were using so you can paste it.

### Resize and move arguments

| Command | Accepted input | Examples |
| --- | --- | --- |
| Resize Window… | width and height, positive whole numbers up to 100000 | `1920x1080`, `1920 1080`, `1920×1080` |
| Move Window… | x and y, whole numbers from -100000 to 100000 | `100,100`, `100 100`, `-100,-50` |

Widths and heights are in points. Negative positions place the window to the left of or above the display origin.

## Commands

Vela has 53 built-in commands. Their IDs are stable and work in `vela://` links and custom scripts.

### Window

| ID | Command |
| --- | --- |
| `toggle-fullscreen` | Toggle Fullscreen |
| `maximize` | Maximize |
| `almost-maximize` | Almost Maximize |
| `maximize-height` | Maximize Height |
| `maximize-width` | Maximize Width |
| `center` | Center |
| `reasonable-size` | Reasonable Size |
| `make-larger` | Make Larger |
| `make-smaller` | Make Smaller |
| `restore` | Restore |
| `resize-window` | Resize Window… |
| `move-window` | Move Window… |

### Halves and edges

| ID | Command |
| --- | --- |
| `left-half` | Left Half |
| `right-half` | Right Half |
| `top-half` | Top Half |
| `bottom-half` | Bottom Half |
| `move-up` | Move Up |
| `move-down` | Move Down |
| `move-left` | Move Left |
| `move-right` | Move Right |

### Thirds

| ID | Command |
| --- | --- |
| `first-third` | First Third |
| `center-third` | Center Third |
| `last-third` | Last Third |
| `first-two-thirds` | First Two Thirds |
| `center-two-thirds` | Center Two Thirds |
| `last-two-thirds` | Last Two Thirds |
| `top-third` | Top Third |
| `middle-third` | Middle Third |
| `bottom-third` | Bottom Third |

### Fourths, quarters, and sixths

| ID | Command |
| --- | --- |
| `first-fourth` | First Fourth |
| `second-fourth` | Second Fourth |
| `third-fourth` | Third Fourth |
| `last-fourth` | Last Fourth |
| `first-three-fourths` | First Three Fourths |
| `center-three-fourths` | Center Three Fourths |
| `last-three-fourths` | Last Three Fourths |
| `top-left-quarter` | Top Left Quarter |
| `top-right-quarter` | Top Right Quarter |
| `bottom-left-quarter` | Bottom Left Quarter |
| `bottom-right-quarter` | Bottom Right Quarter |
| `top-left-sixth` | Top Left Sixth |
| `top-center-sixth` | Top Center Sixth |
| `top-right-sixth` | Top Right Sixth |
| `bottom-left-sixth` | Bottom Left Sixth |
| `bottom-center-sixth` | Bottom Center Sixth |
| `bottom-right-sixth` | Bottom Right Sixth |

### Displays, windows, and desktops

| ID | Command |
| --- | --- |
| `next-display` | Next Display |
| `previous-display` | Previous Display |
| `next-app-window` | Next App Window |
| `previous-app-window` | Previous App Window |
| `minimize-display` | Minimize Windows on This Display |
| `next-desktop` | Next Desktop |
| `previous-desktop` | Previous Desktop |

`Minimize Windows on This Display` minimizes every regular window on the display that contains the target window, across all apps. It skips windows that are already minimized and Vela's own windows.

`Next Desktop` and `Previous Desktop` send `Control+Right` and `Control+Left`. They follow your Mission Control shortcut settings only when those shortcuts use the default keys.

## How commands place windows

All snaps use the display's visible frame, the area left after the menu bar and Dock. Fraction edges are rounded once per shared edge, so adjacent thirds, fourths, quarters, and sixths meet without gaps.

| Command group | Placement |
| --- | --- |
| Halves, thirds, fourths, quarters, sixths | Exact fractions of the visible frame. |
| Maximize | The whole visible frame. |
| Almost Maximize | The visible frame inset by 24 points on every side. |
| Center | Keeps the current size and centers the window. A window larger than the display stays pinned at the visible top-left so its title bar remains reachable. |
| Reasonable Size | 60% of the visible width and height, capped at 1025 by 900 points, centered. |
| Maximize Height | Fills the visible height at the visible top. Width and horizontal position stay unchanged. |
| Maximize Width | Fills the visible width at the visible left. Height and vertical position stay unchanged. |
| Make Larger, Make Smaller | Changes width by 10% of the visible width and height by 10% of the visible height. The size stays centered, clamps between 200 by 150 points and the visible frame, and stays inside the visible frame. |
| Move Up, Down, Left, Right | Pushes the window to that edge without resizing. The window stays inside the visible frame. |
| Restore | Returns the window to the frame before its most recent geometry command. Repeated Restore presses step further back, up to 20 frames per window. |
| Next Display, Previous Display | Transfers the window to the next display in left-to-right, top-to-bottom order. Relative position and size are preserved and clamped inside the destination's visible frame. |
| Resize Window…, Move Window… | Sets the typed width and height, or the typed top-left position, in global display coordinates. Other values stay unchanged. |

Commands that leave a window at the frame it already has do not add a Restore entry. Scrolling more than 0.5 points away from a target counts as a real change. Fullscreen toggles, window cycling, minimizing, and desktop switches never change Restore history.

## Half repeat modes

The four half commands, `left-half`, `right-half`, `top-half`, and `bottom-half`, can react to repeated presses. Choose the mode in Settings.

| Mode | First press | Repeated press within 2 seconds |
| --- | --- | --- |
| Snap (default) | Snaps to 50% on the current display. | Does nothing new. |
| Cycle sizes | Snaps to 50% on the current display. | Cycles the half through 50%, two-thirds, and one-third of the display. Left and right stay anchored to their edge. Top and bottom stay anchored to theirs. |
| Next display | Snaps to 50% on the current display. | Moves the same half to the next display. With one display it stays where it is. |

A press counts as a repeat only when it uses the same command on the same window, the window is at the previous target frame within 2 points, and no more than 2 seconds have passed. Any other command clears the sequence.

## Custom commands

Custom commands are single-window frames loaded from:

```
~/Library/Application Support/Vela/config.json
```

Vela creates this file with defaults on first launch. You can edit it in Vela's Settings (add, edit, and delete commands) or in a text editor and then choose **Reload Config** from the menu bar or Settings. Vela does not watch the file.

```json
{
  "hotkey": "option-space",
  "halfRepeat": "snap",
  "disabledCommands": ["first-third", "top-left-sixth"],
  "customCommands": [
    {
      "id": "coding",
      "title": "Coding Window",
      "keywords": ["dev", "editor"],
      "frame": {
        "x": { "fraction": 0.0 },
        "y": { "fraction": 0.0 },
        "width": { "fraction": 0.6667 },
        "height": { "fraction": 1.0 }
      }
    },
    {
      "id": "notes-corner",
      "title": "Notes Corner",
      "keywords": ["scratch"],
      "frame": {
        "x": { "fraction": 1.0, "offset": -424 },
        "y": { "fraction": 0.0, "offset": 24 },
        "width": { "pixels": 400 },
        "height": { "pixels": 600 }
      }
    }
  ]
}
```

Each frame component (`x`, `y`, `width`, `height`) is one of two shapes:

- `{"fraction": 0.5}` or `{"fraction": 0.5, "offset": -20}`. The value is the fraction of the visible frame's width for x and width, or height for y and height. The optional offset is in points. For x and y, the fraction starts at the visible frame's left or top edge.
- `{"pixels": 400}`. For width and height this is a fixed size in points. For x and y it is an offset from the visible frame's top-left corner.

A fractional x or width of `1.0` with a negative offset anchors a window to the right edge, as `notes-corner` shows. A fractional y or height of `1.0` with a negative offset anchors it to the bottom edge.

Limits and validation:

- IDs use lowercase letters, digits, and single hyphens, up to 48 characters. They cannot repeat or reuse a built-in ID.
- Titles are non-empty and at most 80 characters.
- Keywords are optional. Each is at most 32 characters, and a command accepts up to 8 keywords.
- Fractions are between 0 and 1. Pixel values and offsets are finite and within ±1,000,000. Width and height must resolve to a positive size.
- An invalid custom command is skipped with a warning that points to the field. Other commands still load. A file that is not a JSON object leaves your last good configuration active and shows an error.
- If `config.json` has warnings when you save from Settings, Vela copies the untouched file to `config.json.bak` before rewriting it. Settings shows an orange notice so you can recover skipped entries from the backup.

Saved edits are written atomically. A shortcut that another app already owns is rejected before anything changes. If the configured shortcut failed to register at startup, unrelated edits and reloads still apply and Settings keeps showing that the shortcut is not active.

## Disabling commands

Add command IDs to `disabledCommands` in `config.json` to hide commands you don't use from the launcher:

```json
{
  "disabledCommands": ["first-third", "top-left-sixth", "notes-corner"]
}
```

Use any built-in ID from the [Commands](#commands) tables or the ID of a custom command. Disabled commands are removed from the launcher's default list, search results, and Recent section, and categories with no remaining commands are omitted. They still work through `vela://` links and custom scripts.

Every entry must be a valid command ID that matches a built-in or loaded custom command. Invalid, duplicate, or unknown entries are skipped. An invalid or unknown entry produces a config warning in Settings pointing to its array index, such as `disabledCommands[1]`; duplicate entries are ignored silently. If you rename a custom command in Settings, its disabled state follows it. Deleting a custom command also removes it from `disabledCommands`.

## Settings

Open Settings from the Vela menu bar item or with `⌘,` while Vela is active.

- **General.** Choose the launch shortcut from `⌥Space`, `⌃Space`, `⌃⌥Space`, `⇧⌥Space`, `⌥⌘Space`, and `⌘Space`. Choose the half repeat mode.
- **Accessibility.** Shows whether Vela has permission. Use **Open System Settings** to reach the Accessibility pane and **Recheck** after enabling Vela.
- **Custom Commands.** Add, edit, or delete commands. The editor validates each field as you enter it.
- **Config.** **Reload Config** reads the file again. **Reveal Config File** shows `config.json` in Finder.

If a shortcut cannot be registered, Vela keeps the previous working shortcut and leaves the configuration unchanged.

## Visual design

The launcher's visual design is loaded from an optional `design` object in `~/Library/Application Support/Vela/config.json`. Every field is optional. Omitted fields keep their defaults, and the defaults reproduce the current 680×420 launcher. For example:

```json
{
  "design": {
    "panel": {
      "width": 720,
      "height": 440,
      "cornerRadius": 24,
      "material": "popover",
      "fill": [0.06, 0.03, 0.14, 0.34],
      "border": { "color": "#C4B5FD40", "width": 1 },
      "shadow": true,
      "placement": { "anchor": "center", "offsetX": 0, "topFraction": 0.12 }
    },
    "palette": {
      "selectionFill": "#A78BFA38",
      "selectionStroke": "#C4B5FD52"
    },
    "input": { "height": 32, "style": { "size": 22, "weight": "medium" } },
    "results": {
      "row": {
        "height": 54,
        "cornerRadius": 14,
        "titleStyle": { "size": 16, "weight": "semibold" }
      }
    },
    "icons": { "size": 32, "cornerRadiusRatio": 0.34 },
    "commands": {
      "categories": { "halves": { "color": "#EC4899FF" } },
      "calculator": { "color": "#F97316FF" },
      "overrides": { "left-half": { "symbol": "rectangle.lefthalf.inset.filled" } }
    }
  }
}
```

Colors use sRGB. Write a color as a four-number array `[r, g, b, a]` with each component from 0 to 1, or as hex `#RRGGBB` or `#RRGGBBAA`. Encoded configs use the array form.

`panel.material` accepts `hud`, `sidebar`, `popover`, `menu`, `header`, `underWindow`, `content`, `window`, and `none`. With `none`, the panel draws only its `fill` color. `panel.placement.anchor` accepts `left`, `center`, and `right`. `topFraction` is the distance from the visible screen top to the panel top as a fraction of the visible height. `offsetX` shifts the panel in points. The panel always stays inside the visible frame.

The remaining design groups are `search`, `footer`, `argument`, `onboarding`, and `palette`. The field tables in `Sources/VelaCore/DesignCodec.swift` list every JSON key, and the defaults live in `Sources/VelaCore/Design.swift`. The model covers panel geometry and chrome, palette roles, input and typography styles, search layout, result rows and section headers, empty state, footer badges, argument feedback cards, onboarding tile, buttons, and footnote styles, icon chrome, and command accents.

If a token has an invalid value, Vela uses that token's default and warns with its exact path, such as `design.panel.width`. Other tokens in the same file still apply. Unknown keys also warn and are ignored. Warnings appear in Settings and increase the launcher footer warning count. Choose **Reload Config** from the menu bar or Settings to apply an edited file. The launcher resizes, repositions, and restyles through the normal config transaction. Saving from Settings writes only tokens that differ from defaults, so a file without a `design` object stays that way.

## Designer app

`VelaDesigner.app` is the design playground's companion editor for the complete Vela config. It is built from its own `VelaDesigner` executable target, separate from `Vela.app`, and reuses only the shared launcher renderer in `VelaLauncherUI`. Build and open it with:

```sh
make designer
```

The designer shows the real launcher renderer beside editable controls for General settings, custom commands, disabled commands, every visual design token, and per-command style overrides. Switch between the default launcher (empty query), search, argument, and onboarding scenes to inspect parts of the design that do not appear in the default launcher. Use the inspector filter to find a setting by its JSON path, or click **Inspect** above the preview and then click a text or layout element to show only the config values that affect it. Hover outlines identify the clickable region, and **Clear** returns to the full inspector.

Edits update the preview immediately but do not write the config automatically. **Save** writes `~/Library/Application Support/Vela/config.json` atomically; **Revert** restores the last saved draft, and **Reload** discards the draft and reads the file again. If the loaded file had warnings, Save preserves its untouched contents in `config.json.bak` before writing the sanitized config. After saving, choose **Reload Config** in the running Vela app to apply the changes there.

The designer has the separate bundle ID `dev.john.vela.designer`, so it can run while Vela is open. It does not register a global hotkey, request Accessibility access, handle `vela://` links, or execute launcher results. `make install` installs only Vela; use `make install-designer` if you also want the playground in `/Applications`. To experiment without changing your real config, open it with an alternate file:

```sh
open -n dist/VelaDesigner.app --args --config "$PWD/scratch-config.json"
```

## Deeplinks

Vela registers the `vela://` URL scheme. Deeplinks run the same commands as the launcher without opening the panel. Use `open -g` so the current app stays frontmost. Plain `open` lets LaunchServices bring Vela forward before the link arrives; Vela remembers the app that was active before that activation, so command links still target its focused window.

| URL | Result |
| --- | --- |
| `vela://launcher` | Opens the launcher, capturing the focused window first. |
| `vela://launcher?query=left` | Opens the launcher with the search field prefilled. |
| `vela://run?command=left-half` | Runs a command by ID. Custom command IDs work here too. |
| `vela://run?command=resize-window&arg=1920x1080` | Runs an argument command. |
| `vela://run?command=move-window&arg=100,100` | Moves the window to x 100, y 100. |
| `vela://resize?width=1920&height=1080` | Resizes the focused window. |
| `vela://move?x=100&y=100` | Moves the focused window. Negative values are allowed. |

Quote URLs in a shell because `&` separates commands:

```sh
open -g "vela://run?command=left-half"
open -g "vela://resize?width=1200&height=800"
open -g "vela://move?x=-100&y=50"
open -g "vela://run?command=restore"
```

`vela://run` accepts only `command` and `arg`. `vela://resize` accepts only `width` and `height`. `vela://move` accepts only `x` and `y`. `vela://launcher` accepts only `query`. Missing, duplicate, or unknown parameters, unknown commands, and invalid values show a readable error message instead of failing silently.

You can bind `vela://` URLs in Shortcuts, a launcher, or automation tools to get direct shortcuts for any command. Open launcher links with plain `open` when you want the panel to come forward:

```sh
open "vela://launcher?query=left"
```

## Not included

These Raycast window-management features are not part of Vela:

- Open Desktop 1…9, Close Desktop, Rename Desktop, and Move to Desktop 1…9. These rely on private window-server calls or fragile UI scripting.
- Multi-window layouts, Create Layout, and Save Current Layout.
- On-screen grid previews while dragging or resizing.

`Next Desktop` and `Previous Desktop` are included because they only need synthetic key events. Vela never moves a window to a specific desktop.

These Spotlight features are also out of scope:

- Contacts, Calendar, Mail, Messages, Reminders, and Music.
- Dictionary definitions, unit conversions, and currency conversions.
- Quick Look previews, inline previews, and file management actions.
- File search outside the home folder or searches by file content.
- Custom web search engines or search suggestions.

## Known limitations

- Vela identifies windows by their `CGWindowID`, read through the private `_AXUIElementGetWindow` symbol. Tiling utilities have used this symbol for years, but it is not public API. If a macOS update removes it, Vela falls back to `CFHash` identity. Restore history and half-repeat state may reset more often in that fallback.
- Vela plans a launcher command from the target frame captured when you opened the launcher. If another process moves the window while the launcher is open, Restore history records the captured frame. The next command re-reads the live frame.
- Restore history, half-repeat state, and recent window commands live in memory and reset when Vela quits. Applications and files do not enter the Recent section.
- File search relies on the Spotlight metadata index for your home folder. Files excluded from Spotlight, on unindexed volumes, or outside your home folder do not appear. `Documents`, `Desktop`, and `Downloads` require allowing Vela under Files and Folders; without that access those folders are omitted. Root search never queries Spotlight; after you run the `Search for "<query>" on files` row, the lookup waits for a short debounce, so file results can appear a moment later.
- The application catalog refreshes in the background when it is older than 60 seconds. Opening the launcher does not wait for that scan. An app installed while Vela is running can take a moment to appear, and an already-open launcher picks it up when the refresh lands.
- Calculator formatting keeps 10 decimal places. It does not do exact rational arithmetic or symbolic math.
- Web search always opens Google, even if another browser or search engine is your default.
- Opening the launcher does not wait on Accessibility. A window command still reads the focused window on the main thread, with a short timeout. A hung app can delay that command by a fraction of a second. If Return is pressed before the read lands, the command waits for it. Minimize on Display visits apps one at a time.
- `Next Desktop` and `Previous Desktop` send `Control+Right` and `Control+Left` regardless of custom Mission Control shortcuts.
- On a warm launch, macOS activates Vela before delivering a `vela://` link. To keep the target window useful, Vela tracks the last external app that was active and targets it when Vela has no visible window of its own. A visible Settings or launcher window keeps the strict rule that Vela never targets itself, so close Settings before running a command link with plain `open`, or use `open -g`.
- `Toggle Fullscreen` uses native macOS fullscreen through the window's `AXFullScreen` attribute. Apps that do not support that attribute report an error instead of imitating fullscreen with Maximize.
- Vela is ad-hoc signed with an identifier-based designated requirement and is not sandboxed. Local rebuilds keep the Accessibility grant, but any local app claiming the bundle ID `dev.john.vela` satisfies that requirement. Install only builds you trust, and do not distribute Vela through the Mac App Store in this form.

## Development

```sh
make test             # run the VelaCore, VelaLauncherUI, VelaDesigner, and VelaProfiling tests
make build            # debug build of the package
make app              # release build, Vela.app assembly, ad-hoc codesign into dist/
make designer-app     # release build, VelaDesigner.app assembly, ad-hoc codesign into dist/
make designer         # build and open dist/VelaDesigner.app
make install          # build Vela.app, copy it to /Applications, and add it as a login item
make install-designer # build VelaDesigner.app and copy it to /Applications
make run              # build and open dist/Vela.app
make smoke            # launch a preview instance, check panel and HUD windows, save screenshots to dist/verify/
make profile          # measure release workloads without a baseline
make profile-check    # gate release workloads against Perf/baselines/macos-arm64-swift6.1.json
make profile-baseline # record a new baseline for this machine and toolchain
make profile-list     # list profiler workloads and thresholds
make profile-compare  # compare two baselines (ARGS="--baseline old.json --current new.json")
make clean            # remove build products and dist/
```

`make profile-check` runs deterministic, in-memory release workloads for command search, unified launcher search, file-result ranking, calculator, argument parsing, deeplinks, command catalog construction, geometry, config codecs/editing, design fields/editing, window-command state flow, and design-inspection hit testing. Each workload runs in fresh isolated child processes and is measured in retired CPU instructions per operation (`proc_pid_rusage`), with current-thread CPU time as a fallback. Results are checked against a baseline keyed by architecture, Swift minor version, build configuration, platform, and metric. A gate fails only when a workload exceeds both its per-workload threshold and the absolute floor, the median shift is statistically significant, and a fresh confirmation rerun repeats the regression. Checksum mismatches mean a workload's outputs changed and require a deliberate baseline refresh.

Baselines live in `Perf/baselines/`. Recording is explicit (`make profile-baseline`) and refuses to bless a checksum change or a workload more than 25% slower unless `--force` is passed. Use `ARGS` to filter or emit an artifact, for example `make profile-check ARGS="--filter search --format json --output dist/profile.json"`. Hosted or different machines report `NEW` rather than comparing incompatible numbers; use `--require-baseline` in CI on a pinned runner whose baseline is committed. Real Spotlight/mdfind I/O, Accessibility/Apple Events, AppKit window presentation, SwiftUI rendering, and filesystem catalog scans depend on the user's machine and are intentionally not gated. Keep profiling separate from `make test`; unit tests cover the harness and workload checksums, not timing assertions.

`make smoke` builds a separate preview copy at `dist/VelaPreview.app` with bundle ID `dev.john.vela.preview`, so it can run while your installed `/Applications/Vela.app` stays open. It launches the preview copy with Accessibility checks bypassed and an isolated config file at `dist/verify/preview-config.json`, skips hotkey registration in that copy, addresses links to that copy only, captures screenshots for window-command, application, calculator, file-search option, file-search mode, web-search, setting, Finder, Shut Down, Lock, and HUD states in `dist/verify/`, quits only the preview process, and unregisters the preview bundle from LaunchServices so `vela://` links continue to open your installed app. It needs a graphical session and Screen Recording permission for `screencapture`. The preview copy skips the Files-and-Folders prompt, so its file screenshots show only unprotected home folders. Because smoke uses its own config file, the 680×420 assertion still checks the default design after you customize your own config.

This machine's system Command Line Tools have a broken SwiftPM manifest library and no XCTest. A working Swift 6.1.2 toolchain is installed at `~/.local/share/vela-toolchain`. The Makefile and build script use `VELA_SWIFT` if set, then that local toolchain, then `swift` from `PATH`. On a healthy Mac with Xcode or current Command Line Tools, plain `swift` works. Tests use Swift Testing, which ships with the Swift 6 toolchain.

The local toolchain and the system linker make the release link step print `warning: input verification failed` notes for object files. The build still completes, `make smoke` launches the bundle and checks its windows, and debug builds have no warnings. Reinstalling the system Command Line Tools removes the notes.

The package has six source targets and four test targets:

- `VelaCore` is a pure library that owns geometry, commands, search, arguments, config parsing and validation, config file persistence, design editing, deeplinks, history, repeat state, launcher state, and the `VelaState` reducer. It imports only Foundation and CoreGraphics.
- `VelaLauncherUI` is the shared launcher presentation layer used by both executables. It owns the real `LauncherPanelView` renderer, SwiftUI design bindings, panel controller, screen geometry, and the design inspection metadata/hit testing used by the playground.
- `VelaApp` is the actual Vela executable shell. It owns AppKit windows, the Carbon hotkey, Accessibility calls through `AXWindowSystem`, config actions, Settings, HUD, and the status bar. It has no designer code paths.
- `VelaDesigner` is the design playground executable. It owns the live designer window and model, the custom-command editor, and the preview scenes. It does not register hotkeys, request Accessibility access, handle `vela://` links, or execute launcher results.
- `VelaProfiling` owns the performance measurement clock, statistics, checksums, baseline schema, workload corpus, and process-isolated runner for the profiler.
- `VelaProfiler` is the profiler executable (`list`, `run`, `check`, `record`, `compare`).
- `VelaCoreTests` covers the pure core, including exhaustive design-schema editing and codec round-trips.
- `VelaLauncherUITests` covers renderer-level playground behavior such as inspection target hit testing.
- `VelaDesignerTests` covers the designer's preview scenes.
- `VelaProfilingTests` covers profiler statistics, Mann-Whitney significance, baseline compatibility/comparison, workload checksums, and the measurement clock.

`VelaState.handle(_:now:)` consumes events and returns effects. `AppController` is the only state owner and the only effect interpreter. Launcher input and `vela://` links both reach the same invocation path. History and recent commands are committed only after the window operation succeeds.

To preview the launcher UI without Accessibility permission when no other Vela copy is running, launch the bundle with the development flag and open a prefilled launcher link:

```sh
open -n dist/Vela.app --args --ui-test
open -a "$PWD/dist/Vela.app" "vela://launcher?query=left"
```

To open the argument step directly for layout checks, pass a command ID that takes an argument:

```sh
open -n dist/Vela.app --args --ui-test --ui-test-argument resize-window
```

To test a design against an alternate config file without touching your real config, pass `--config`:

```sh
open -n dist/Vela.app --args --ui-test --config "$PWD/design/scratch-config.json"
open -a "$PWD/dist/Vela.app" "vela://launcher?query=left"
```

When an installed Vela is already running, use the preview copy built by `make smoke` so the two instances stay separate:

```sh
open -n dist/VelaPreview.app --args --ui-test
open -a "$PWD/dist/VelaPreview.app" "vela://launcher?query=2%2B2"
pkill -f 'dist/VelaPreview.app/Contents/MacOS/Vela'
```

The preview flags only bypass the permission screen for screenshots and layout checks. Commands still require real Accessibility permission, and preview mode does not request Files-and-Folders access.

Configuration lives at `~/Library/Application Support/Vela/config.json`. Accessibility permission cannot be granted from tests, so `make test` covers the pure core, and real window movement is checked with the deeplink commands in [Deeplinks](#deeplinks) after you grant access.
