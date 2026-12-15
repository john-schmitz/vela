# Vela build todolist

## Feature playbook (verbatim steps)

- [x] Read the Principles section in full. (First item; done before any task reasoning.)
- [x] 1. `how` over the affected subsystem. (Done: greenfield, no existing subsystem. `how` loaded; grounding is the macOS AX/NSScreen boundary described in design/BRIEF.md.)
- [x] 2. `architect` for parallel design exploration. (Done: candidate-1 and candidate-2 drafted; cross-judge scored them; lead picked candidate-2 as base with grafts from candidate-1 in design/SYNTHESIS.md.)
- [ ] 3. Throughput checkpoint:
  - [ ] **Blocking first steps.** Design synthesis -> package scaffold -> VelaCore with green tests. Gates run before app work.
  - [ ] **Independent workstreams.** VelaCore (`Sources/VelaCore`, `Tests/VelaCoreTests`) and VelaApp (`Sources/VelaApp`, `Resources`, `Scripts`, `Makefile`) are disjoint after the core API freezes. README can be drafted by the lead while VelaApp is built.
  - [ ] **Shared mutable state.** Lead owns `Package.swift`, `TODOS.md`, `design/`, git index, and `.build`; delegates own disjoint directories and never commit. Core then app run sequentially because both share the SwiftPM build directory and the app compiles against the core API.
  - [ ] **Smallest safe decomposition.** Two workers: one core owner, then one app owner. A single worker for all code would serialize identically while carrying a larger context, and parallel core+app before the API compiles would create false starts.
- [ ] 4. Delegate code-writing to a subagent with specific scope, data shape, organizing structure, and success criteria; review its diff. (Core owner: pending; app owner: pending.)
- [ ] 5. Verify on the matching surface.
- [ ] 6. Commit small, ordered, verified units.
- [ ] 7. If the design is contested, `interrogate` before shipping.
- [ ] 8. Run Opening a PR. (skip when no git remote exists: local-only project)
