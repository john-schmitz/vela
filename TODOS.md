# Vela build todolist

## Feature playbook (verbatim steps)

- [x] Read the Principles section in full. (First item; done before any task reasoning.)
- [x] 1. `how` over the affected subsystem. (Done: greenfield, no existing subsystem. `how` loaded; grounding is the macOS AX/NSScreen boundary described in design/BRIEF.md.)
- [x] 2. `architect` for parallel design exploration. (Done: candidate-1 and candidate-2 drafted; cross-judge scored them; lead picked candidate-2 as base with grafts from candidate-1 in design/SYNTHESIS.md.)
- [ ] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Design synthesis -> package scaffold -> VelaCore with green tests (164 passing, reviewed). Gate cleared before app work.
  - [x] **Independent workstreams.** VelaCore (`Sources/VelaCore`, `Tests/VelaCoreTests`) and VelaApp (`Sources/VelaApp`, `Resources`, `Scripts`, `Makefile`) delivered by separate owners. README drafted by the lead while VelaApp was built.
  - [x] **Shared mutable state.** Lead owned `Package.swift`, `TODOS.md`, `design/`, git index, and `.build`; delegates owned disjoint directories and never committed. Core then app ran sequentially because both share the SwiftPM build directory and the app compiles against the core API.
  - [x] **Smallest safe decomposition.** Two workers: one core owner, then one app owner. A single worker for all code would serialize identically while carrying a larger context, and parallel core+app before the API compiles would create false starts.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: 164 tests green; app owner: built, launched, screenshotted. Lead review plus 3 adversarial reviewers found and fixed warm-URL focus/guard bugs, Settings-close focus, onboarding wording, partial setFrame rollback, config backup, IME pass-through, editor units/precision, desktop activation wait, bounded caches, and shell transaction duplication. Final: 171 core tests green, zero-warning debug build.)
- [x] 5. Verify on the matching surface. (Verified: 171 Swift Testing checks, `make app` release build + plist lint + strict codesign, `make smoke` preview launch with 680x420 panel window and 500x132 HUD window probes + screenshots + HUD dismissal, first-run onboarding, single-instance exit, URL delivery, error HUD. Not verifiable here and explicitly flagged: real AX window operations, Carbon hotkey delivery, focus restoration, and mouse/key input inside the panel because Accessibility permission is unavailable on this machine. Manual checklist is in README.)
- [x] 6. Commit small, ordered, verified units. (Three commits: design docs, VelaCore, VelaApp shell + build/smoke. One follow-up commit for review fixes and review record.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Done: 3 independent adversarial reviewers; verdict, resolutions, and dismissed findings recorded in design/REVIEW.md.)
- [ ] 8. Run Opening a PR. (skip when no git remote exists: local-only project)

## Spotlight round (Round 2)

- [x] Read the Principles section in full. (First item; read in Round 1, applied again here.)
- [x] 1. `how` over the affected subsystem. (Done: lead read Search.swift, VelaState search/selection/submit, LauncherView, AppController dispatch/effects, LauncherPanelView rows, and tested mdfind response time and exclusions.)
- [x] 2. `architect` for parallel design exploration. `architect skipped: existing reducer/effect architecture extends directly with typed unified rows and ambient data events; no new architectural fork.` Contract recorded in design/SPOTLIGHT.md.
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Unified search API, calculator, and application/file ranking frozen in VelaCore with 208 tests before shell work.
  - [x] **Independent workstreams.** Core (`Sources/VelaCore`, `Tests/VelaCoreTests`) then shell (`Sources/VelaApp`, `Scripts/verify-ui.sh`). Lead handled README/SYNTHESIS updates, TCC folder-access consent, review fixes, and final install.
  - [x] **Shared mutable state.** Lead owned Package.swift, design docs, TODOS, git index, and /Applications install. Delegates owned disjoint directories and never committed. Core then app ran sequentially on the SwiftPM build directory.
  - [x] **Smallest safe decomposition.** Two sequential owners: core model and tests, then shell data sources, effects, and UI. Parallel split would race on an unfrozen public API.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: 208 tests; app owner: shell/UI/smoke; lead review added Files-and-Folders consent and TCC-aware file searching.)
- [x] 5. Verify on the matching surface. (Automated: 209 tests, zero-warning debug build, signed release, preview smoke screenshots for commands, Safari, calculator, files, web fallback, HUD; installed Vela untouched during checks. Manual after restart: quit old PID and reopen /Applications/Vela.app, allow the Files-and-Folders prompts on first file search, launch an app, copy a calculation, open a file or folder, trigger the web fallback.)
- [x] 6. Commit small, ordered, verified units. (Round 2 commits: core unified search, shell Spotlight wiring, review hardening; installed to /Applications/Vela.app.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Two adversarial reviewers ran on Round 2; every finding was addressed or verified, no residual blockers. Summary added to design/SPOTLIGHT.md.)
- [x] 8. Run Opening a PR. (skip: local-only repo, no remote)

## System Settings search follow-up

- [x] Read the Principles section in full. (Carried from earlier rounds.)
- [x] 1. `how` over the affected subsystem. (Lead verified ExtensionKit settings pane discovery via `EXExtensionPointIdentifier == com.apple.Settings.extension.ui` and tested `x-apple.systempreferences:<bundleID>` opens panes; 50 panes found.)
- [x] 2. `architect` for parallel design exploration. `architect skipped: straightforward extension of the existing ambient-row model and effect switch.` Contract in design/SETTINGS.md.
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Freeze SystemSettingItem/ResultID/row/effect API in core with tests.
  - [x] **Independent workstreams.** Core then shell; lead handles docs, smoke verification, and install.
  - [x] **Shared mutable state.** Lead owns Package.swift, docs, TODOS, git, /Applications install; delegates own disjoint dirs.
  - [x] **Smallest safe decomposition.** Two sequential owners for core and shell; no parallel API race.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: 223 tests in isolated mirror; app owner: SettingsCatalog 49 panes, openSetting effect, gear row style, wifi screenshot; lead reviewed SettingsCatalog and screenshot.)
- [x] 5. Verify on the matching surface. (223 tests, zero-warning debug build, signed release, preview smoke including setting.png; installed PID untouched. Manual after restart: search a pane such as wifi, dark mode, or full disk access and press Return to open System Settings.)
- [x] 6. Commit small, ordered, verified units. (System Settings follow-up commit and /Applications install.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Not contested; lead review plus preview smoke completed; no findings blocking.)
- [x] 8. Run Opening a PR. (skip: local-only repo, no remote)

## Design iteration lab (config-driven launcher window)

- [x] Read the Principles section in full. (First item; read as skill content for this round.)
- [x] 1. `how` over the affected subsystem. (Lead traced Config/ConfigCodec/ConfigStore/AppController/LauncherPanelController/LauncherPanelView/HUDController/Scripts/verify-ui.sh; grounding in design/design-config-grounding.md.)
- [x] 2. `architect` for parallel design exploration. (Two runners produced candidates A/B; cross-judge scored B 27/30, A 25/30. Base B with grafts from A: panel shadow token, #FF9F0A orange defaults, lab bounds assertion; fixed shared HUD helper deletion, sorted map warnings, absolute paths, argument-scene target, edge override colors. Recorded in design/DESIGN_ITERATION.md.)
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Freeze the design token model and config contract in VelaCore with tests before shell/UI work.
  - [x] **Independent workstreams.** Core design model/config decoding and tests; then app theme wiring, panel updating, design lab script, docs.
  - [x] **Shared mutable state.** Lead owns Package.swift, Makefile, design docs, TODOS.md, sample variants, git index, and final verification; delegates own disjoint files and do not commit.
  - [x] **Smallest safe decomposition.** Sequential core then app owner because the app compiles against the frozen VelaCore design API; one app owner keeps theming and lab harness aligned.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: `Sources/VelaCore/Design*.swift`, Config integration, 31 tests; lead review added COW comment. App owner: theme conversion/environment, view/panel/store/options/AppDelegate wiring, `DesignLabController`, `Scripts/design-lab.sh`, smoke isolation; lead reviewed diff, ran 254 tests, smoke, sample lab, and 20-variant lab.)
- [x] 5. Verify on the matching surface. (254 tests, release/app build, `make smoke` all PASS at 680×420, sample design lab 6/6 zero warnings, 20-variant exploration 20/20 captures zero warnings with window-bounds assertions and 1672×2924 contact sheet; installed app PID and real config unchanged; manual real-AX movement/live-reload click-through not re-run and flagged in design doc.)
- [x] 6. Commit small, ordered, verified units. (Checkpoint chain on branch `design/config-iteration` in `/Users/john/Documents/vela-design-iteration`: `1246349` synthesis docs, `51bc170` core model, `cdfbe14` app/lab, `8d595f1` docs/exploration, plus review-fix follow-up. Never master/main.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Not contested: both architecture candidates converged; cross-judge scored B 27/30 vs A 25/30 and lead grafted review fixes; no unresolved design disagreement.)
- [x] 8. Run Opening a PR. (skip: local-only repo, no remote)

## System actions round (Finder, Shut Down, Restart)

- [x] Read the Principles section in full. (First item; read as skill content for this round.)
- [x] 1. `how` over the affected subsystem. (Lead traced AppCatalog, FuzzySearch/SearchResults, ambient row kinds, VelaState submit/effects, AppController effects, LauncherPanelView icons, command accent design tokens, and verify-ui.sh. Finder lives at /System/Library/CoreServices/Finder.app outside the scanned app roots.)
- [x] 2. `architect` for parallel design exploration. `architect skipped: extends the existing ambient-row and effect model (ApplicationItem/SystemSettingItem precedent); no new architectural fork.` Contract recorded in design/SYSTEM_ACTIONS.md.
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Freeze SystemAction enum, search scoring/ranking, row kind, and runSystemAction effect in VelaCore with tests.
  - [x] **Independent workstreams.** Core (`Sources/VelaCore`, `Tests/VelaCoreTests`) then app shell (`Sources/VelaApp`, `Resources`, `Scripts/verify-ui.sh`); lead owns README, design docs, TODOS, final verification, commit, and install.
  - [x] **Shared mutable state.** Lead owns docs, TODOS, git index, and `/Applications/Vela.app`; delegate owns code and tests only and does not commit. Core then app are sequential because the shell compiles against the core API.
  - [x] **Smallest safe decomposition.** One implementation owner for the small coupled core and shell change; lead reviews the diff and verifies separately.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (One owner implemented the 11-point contract in core, shell, plist, smoke script, and 8 new tests. Lead review applied comment-sicko findings: replaced magic tie-priority numbers and file-cap check with typed `CandidateKind`, and renamed `recoverFocusAfterFailedOpen` to `restorePreviousAppFocus` for its new cancel and failure callers.)
- [x] 5. Verify on the matching surface. (262 tests pass; debug build and release bundle build clean aside from the documented toolchain link notes; `make smoke` passed all states at 680×420 including Finder and Shut Down screenshots inspected; plist lint, `bash -n`, and `osacompile` syntax checks for both power scripts passed. Destructive checks not run and flagged for manual confirmation: opening Finder from the row, the power confirmation alert cancel path, Automation permission prompt, and real shut down or restart.)
- [x] 6. Commit small, ordered, verified units. (Feature commit `aae129f` includes core, shell, tests, plist, and smoke script; docs commit follows.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Not contested: extends the ambient-row model with one enum and one effect; no reviewer disagreement.)
- [x] 8. Run Opening a PR. (skip: local-only repo, no remote)

## Lazy file search action

- [x] Read the Principles section in full. (First item; loaded as skill content for this round.)
- [x] 1. `how` over the affected subsystem. (Lead traced Search/SearchResults, LauncherView modes, VelaState query/submit/escape/move/highlight, AppController dispatch and file sync, FileSearchService, LauncherPanelView rows, and affected tests.)
- [x] 2. `architect` for parallel design exploration. `architect skipped: existing reducer/mode/effect architecture extends directly with one lazy FileSearch mode and an action row; no new subsystem boundary.` Contract in design/FILE_SEARCH.md.
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Freeze the lazy file-search contract and core mode/row/events API with tests before shell wiring.
  - [x] **Independent workstreams.** Core (`Sources/VelaCore`, `Tests/VelaCoreTests`) then shell (`Sources/VelaApp`, `Scripts/verify-ui.sh`) owned by one sequential owner; lead owns docs (`README.md`, `design/FILE_SEARCH.md`, `TODOS.md`), review, verification, and commits.
  - [x] **Shared mutable state.** Another session was editing the main checkout for system actions, so this round ran in an isolated worktree at `/Users/john/Documents/vela-lazy-file-search` on `feature/lazy-file-search` and was rebased onto main after that round landed. Lead owns docs, git index, and verification; delegate owns source, tests, and verify script only and never commits.
  - [x] **Smallest safe decomposition.** One code owner moves core first, then shell against the frozen VelaCore API; parallel split would race on the shared API and build directory.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (One owner implemented the core mode/action row, lazy AppController sync, panel placeholder/hints/icon, preview flag, smoke capture, and tests. Lead review added a same-query no-op guard in file-search mode with a regression test; diff reviewed and rerun.)
- [x] 5. Verify on the matching surface. (Rebased onto main after system actions landed: 285 tests pass, debug build has zero compiler warnings, `make smoke` passed all states at 680×420 including `file-option.png` root action row above the web row and `file.png` file-search mode with results and `esc Back` hints. Real TCC consent prompt was not re-triggered in preview mode and remains manual.)
- [x] 6. Commit small, ordered, verified units. (Feature commit `493337f` includes core, shell, tests, smoke script, and the system-actions test integration; docs commit follows on `feature/lazy-file-search`.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Not contested: lazy file-search mode extends the existing reducer/mode/effect model with one action row and one mode; lead diff review and preview smoke completed with no blocking findings.)
- [ ] 8. Run Opening a PR. (Pending.)

## Lock system action

- [x] Read the Principles section in full. (First item; loaded as skill content for this round.)
- [x] 1. `how` over the affected subsystem. (Lead traced `SystemAction`, `FuzzySearch`/`SearchResults`, `VelaState` submit effects, `AppController` system-action confirmation/runner, `LauncherPanelView` command icons, `CommandStyleDesign`, `verify-ui.sh`, and `SettingsCatalog` Lock Screen pane.)
- [x] 2. `architect` for parallel design exploration. `architect skipped: extends the existing SystemAction row and runSystemAction effect with one enum case and metadata; no new subsystem boundary.`
- [x] 3. Throughput checkpoint:
  - [x] **Blocking first steps.** Freeze the `SystemAction` metadata, search behavior, icon accent helper, and immediate-lock execution contract in `VelaCore` with tests before shell wiring.
  - [x] **Independent workstreams.** Core (`Sources/VelaCore`, `Tests/VelaCoreTests`) then shell (`Sources/VelaApp`, `Resources`, `Scripts/verify-ui.sh`) owned by one sequential owner; lead owns docs (`README.md`, `TODOS.md`), review, verification, and commits.
  - [x] **Shared mutable state.** Isolated worktree `/Users/john/Documents/vela-lock-action` on `feature/lock-action`; lead owns git index, docs, and verification, delegate owns source, tests, plist, and smoke script only and never commits.
  - [x] **Smallest safe decomposition.** One code owner moves core first, then shell against the frozen VelaCore API; parallel split would race on the shared API and build directory.
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (One owner implemented `SystemAction.lock`, accent helper, immediate-lock runner path, plist, smoke capture, README, and tests. Lead review accepted the Comment Sicko naming finding by extracting `lockScreenShortcutScript`, then re-ran checks.)
- [x] 5. Verify on the matching surface. (287 tests pass; `make smoke` passed all states at 680×420 and `dist/verify/lock.png` shows the Lock `System` row with a lock icon above the separate Lock Screen `Setting` row; plist lint, `bash -n`, and `osacompile` syntax check passed. Real lock execution and the Automation prompt were not triggered because locking would interrupt the session; manual Return on Lock remains the live check.)
- [x] 6. Commit small, ordered, verified units. (Feature commit `ef2f1df` includes core, shell, tests, plist, and smoke script; docs commit follows.)
- [x] 7. If the design is contested, `interrogate` before shipping. (Not contested; extends the ambient-row model with one enum case plus action metadata and immediate execution for non-confirming actions. Lead review and Comment Sicko audit completed; no unresolved disagreement.)
- [ ] 8. Run Opening a PR. (Pending.)
