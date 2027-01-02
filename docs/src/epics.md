# Deliver an epic

An epic delivers one goal made of many tasks as a single pull request.
Tasks start in parallel once they can make useful progress.
They land into the integration branch only after prerequisites land and the integrated head passes checks, and only the epic reaches the default branch.

```mermaid
flowchart TD
    person["Person asks for a goal made of many tasks"]
    orchestrator["Orchestrator agent splits the goal into tasks"]
    epicbranch["Epic branch starts from the default branch on origin"]
    tasks["Each task gets its own subagent and worktree, starting when useful work is possible"]
    taskprs["Task pull requests target the epic branch"]
    taskland["Each task lands once prerequisites have landed and its integrated head passes"]
    tracker["Epic status lists every task, its pull request and state"]
    epicpr["One epic pull request targets the default branch"]
    land["The epic lands like one reviewed change"]

    person --> orchestrator
    orchestrator --> epicbranch
    epicbranch --> tasks
    tasks --> taskprs
    taskprs --> taskland
    taskland --> tracker
    tracker --> epicpr
    epicpr --> land
    taskland -->|"questions go to the orchestrator, then the person"| orchestrator
```

## Parts

| Part | How it's set up now | Lives in |
| --- | --- | --- |
| Epic commands | Start, status and submit own the integration branch and its one pull request | [epic.blood](../../src/epic.blood) |
| Task worktrees | Each task branches from the latest epic branch in its own worktree | [start.blood](../../src/start.blood) |
| Task landing | Tasks submit when validation is possible, then land after prerequisites land and the integrated head passes, without asking | [submit.md](../../skills/kata/references/submit.md) |
| Epic guide | The orchestrator and subagent split of duties is written for agents | [epic guide](../../skills/kata/references/epic.md) |

## Epic branch

The integration branch is the single place task results collect before facing the default branch.

- **What goes in:** an epic name, taken from the latest default branch on origin.
- **What comes out:** an epic branch pushed to origin, ready for task branches to start from.
- **Who uses it:** every task subagent, and the orchestrator tracking them.
- **What it relies on:** origin holding the branch, since tasks start from its latest state.

## Task worktrees

Each task is small enough for one subagent to own from first edit to landing.

- **What goes in:** a task name under its epic, started from the latest epic branch.
- **What comes out:** a task branch recorded with the epic branch as its base.
- **Who uses it:** the task's subagent, which submits and carries its own run to landing.
- **What it relies on:** shared interfaces agreed in advance, each with a named owner. See [the epic start decision](../decisions.md) for why useful tasks do not wait for a dependency's whole review cycle.

## Task landing

Tasks land without asking once prerequisites have landed and the head integrated with the updated epic branch passes checks.

- **What goes in:** a task pull request aimed at the epic branch, with its reviewed head.
- **What comes out:** the task merged into the integration branch, ready for the epic pull request.
- **Who uses it:** the task subagent, reporting back what landed and what is still open.
- **What it relies on:** landed prerequisites, validation of the integrated head, and the pipeline's regular checks, with the lint step deferred to the epic.

## Epic pull request

The epic submits once, carrying every landed task's intent into one reviewed change.

- **What goes in:** the settled epic branch and the intents of its merged task pull requests.
- **What comes out:** one pull request into the default branch, checked by the full pipeline.
- **Who uses it:** the orchestrator, the only agent who touches the default branch.
- **What it relies on:** every needed task landed, and questions already answered staying settled.

## When work stops

A task's open question pauses that task, not the whole epic or its sibling tasks.

- The task subagent brings the question to the orchestrator, who brings it to the person.
- The person's answer goes back to that task through the orchestrator's briefing.
- Epic status shows which tasks are still moving while one waits for an answer.
