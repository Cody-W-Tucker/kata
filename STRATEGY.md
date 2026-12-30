# Kata Strategy

## Vision

A kata is a set sequence of moves, practiced until it is second nature.
Kata holds how work moves from a goal to a merged change, as commands an agent runs instead of prose it has to relearn.

Its partner is Kiwari, published today as the playbook in `dev-templates`.
Kiwari answers "is it good?" and Kata answers "what happens next?".

## What belongs here

- Epics and tasks: opening an epic for a goal, planning it, recording what depends on what, and naming the next step.
- The moves of a change: start, submit, status, land and clean up, for one change, a stack or an epic with many tasks.
- Questions for the person, and the policy for approvals and merges.

## What stays in Kiwari

- Rules, lint, language server diagnostics, end-of-turn checks, templates and the doctor.
- The pipeline's configuration, the shared GitHub workflows and repository protection.

## Boundaries

- Kata calls Kiwari. Kiwari never calls Kata and knows nothing about epics.
- Kata saves only what nothing else knows. Whether a change is green or landed is read from No Mistakes and GitHub.
- A question pauses the task that raised it, not the whole epic.
- Work can continue from saved state after the session that started it ends.
- Inside Kata, names follow common industry terms: epic, task, stack, submit, land. "Gate" means a check that must pass, nothing else.
