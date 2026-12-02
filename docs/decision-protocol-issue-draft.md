# [HLR] Make the Decision Protocol an interface: confirm, decide, park

Draft issue body for sgbett/dotfiles-claude, label `project:hlr`. Not yet raised; delete this file once it is. The work it describes is on branch `claude/pensive-edison-b7hfmq`.

## Problem

The Decision Protocol was written as a guard against acting without enough thought. Models now give decisions more thought, so that half of the concern has eased. The half that hasn't is the owner's exposure to decisions, which is where the collaboration pays: the owner often holds the one fact that changes the answer.

The cost has moved. More decisions arrive, across more concurrent projects, and each one costs the owner a context switch. The protocol said when to stop and ask but nothing about what the ask should look like, so picking one up meant going back into the session to find out what was checked.

Three smaller problems sat alongside:

- "TBC" meant two things: a marker the owner writes in a brief, and a decision Claude brings for ratification.
- The "≥80% confident" test for giving a recommendation was self-assessed, and confidence is highest exactly where a fact is missing unnoticed.
- The Brainstorming section mostly restated the protocol, and its `ultrathink` instruction is documented only for a typed prompt or skill content, not for `CLAUDE.md`.

## Approach

Keep the gate as it is and give what arrives at it a shape.

- **Confirm or decide.** A confirm is a decision Claude has worked through and can state the criterion for. A decide turns on something only the owner holds. Each is labelled as what it is.
- **A confirm is answerable cold.** It carries the decision, the recommendation and its criterion, the runner-up, what was verified against what was assumed, and what "yes" sets off. The verified-against-assumed split points attention at the edge rather than at the whole argument.
- **Park, don't take.** Inside authorised work, an outcome-shaping decision is parked and presented, never taken and reported. A decision already made gets passive acceptance; the choice has to come before its consequence.
- **Instruction files earn their length.** Judged by what Claude does with them, not by how they read.

The measure of success is how often the owner catches the one thing, not how quickly a confirm is approved. A confirm tuned for frictionless approval turns the owner into a certifier of machine paperwork.

## Acceptance criteria

- [x] The Decision Protocol in `CLAUDE.md` states the gate once, defines confirm and decide, gives the shape of each, and says that decisions inside authorised work are parked and presented.
- [x] The Brainstorming section is gone, with its option-shaping carried by the shape of a decide.
- [x] The plan-mode notice at the top of `CLAUDE.md` is a clause of the gate.
- [x] `CLAUDE.md` states that instruction files earn their length.
- [x] `/do` and the workflow guide are checked against the new protocol. Result: no change. `/do`'s "wouldn't bet 4:1" rule is its own delegation for choosing a path, and with the "≥80%" line gone nothing restates it.
- [ ] The technical-analyst's memory pointer for "TBC means ask" still points at text that says what it claims. It lives in `agent-memory/`, outside git, so this is checked on the laptop.
- [ ] After a fortnight of use: confirms from real sessions can be answered without opening the session, decisions inside `/do` runs are parked rather than taken, and the folded plan-mode clause still holds after ExitPlanMode. Record what was seen here.

## Context

- Refs #53: when a rule changes, its restatements are fixed in the same change. The remaining mentions are in `docs/config-housekeeping-plan.md`, a dated record, left as written.
- `/plan:brainstorm` was retired in #9 with three recorded uses, on the grounds that the Brainstorming section covered it.
- A decision record of this shape is also the unit the Amanuensimus roadmap asks for under disclosure integrity ("task-level AI involvement plus the locus of human verification"). Nothing there has been changed.
