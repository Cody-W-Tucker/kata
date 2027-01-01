# Introduction

Kata moves work from a goal to a merged change as commands an agent runs.
Kiwari judges whether a change is good, and Kata decides what happens next.

## How it fits together

```mermaid
flowchart TD
    person["Person asks for a goal"]
    agent["Agent chooses the route and works in a worktree"]
    change["One change reaches a pull request"]
    stacks["Stacked layers reach separate pull requests"]
    epics["Epic tasks land into one integration branch"]
    pipeline["No Mistakes reviews and checks each submitted change"]
    kiwari["Kiwari supplies the lint, docs and gate checks"]
    github["GitHub holds the pull requests and the merged result"]
    land["Reviewed heads land together where a stack requires it"]
    checks["Kata itself is built and checked in Nix and Blood"]

    person --> agent
    agent --> change
    agent --> stacks
    agent --> epics
    change --> pipeline
    stacks --> pipeline
    epics --> pipeline
    kiwari --> pipeline
    pipeline --> github
    github --> land
    checks --> agent
```

The person states the goal and answers questions only they can settle.
The agent picks the route, works in its own worktree and carries the run.
No Mistakes reviews, checks and opens the pull request for each submission.
Kiwari supplies the quality rules behind those checks and the landing gate.
GitHub holds the pull requests, runs its checks and receives the merges.

## Pages

| Page | What its map shows |
| --- | --- |
| [Follow one change](change.md) | One worktree moving through submit, status, land and removal |
| [Stack ordered layers](stacks.md) | Layers merged together, and the Verify check upper layers miss |
| [Deliver an epic](epics.md) | Tasks landing into one integration branch before one epic pull request |
| [Check Kata itself](checks.md) | Blood, Kiwari lint, tests and Nix checks over Kata's own code |
