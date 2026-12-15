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
- [x] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: 164 tests green; app owner: built, launched, screenshotted. Lead review found hotkey-transaction edge case, warning-card tone, config number formatting; fixed and re-verified. Adversarial review running.)
- [ ] 5. Verify on the matching surface. (Unit tests, release build, codesign, preview panel, argument prompt, onboarding, error HUD, first-run, single-instance verified. Real AX/hotkey execution blocked by unavailable Accessibility permission; flagged for manual verification.)
- [ ] 6. Commit small, ordered, verified units. (Two commits landed: design docs, VelaCore. App unit next; follow-ups after review if needed.)
- [ ] 7. If the design is contested, `interrogate` before shipping. (In progress: 3 independent adversarial reviewers over the full changeset.)
- [ ] 8. Run Opening a PR. (skip when no git remote exists: local-only project)
