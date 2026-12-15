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
