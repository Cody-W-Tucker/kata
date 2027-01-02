# Follow one change

One change starts in its own worktree and ends merged, with the worktree removed.
Kata carries the moves, No Mistakes carries the review, and GitHub holds the result.

```mermaid
flowchart TD
    classDef gap stroke:#d33,stroke-width:3px,color:#d33
    person["Person asks for one change"]
    hm["Home Manager module installs kata and appends delivery context to enabled harnesses"]
    g1["GAP: path-valued harness context gets no kata append"]:::gap
    route["Agent reads the route guide and picks one pull request"]
    start["Start creates a named branch in a separate worktree"]
    work["Agent edits and commits only in that worktree"]
    submit["Submit hands the committed branch and intent to No Mistakes"]
    pipeline["Pipeline reviews, checks, pushes and opens the pull request"]
    status["Status reads the run and the pull request head"]
    land["Land merges the reviewed head after reading pipeline commits"]
    remove["Remove deletes the worktree and branch only when nothing is missing"]
    primary["Primary checkout stays untouched until land fast-forwards it"]

    person --> hm
    hm -->|"installs kata and seeds each enabled harness with the delivery instruction"| route
    hm -.-> g1
    g1 -.-> route
    person --> route
    route --> start
    start --> work
    work --> submit
    submit --> pipeline
    pipeline --> status
    status --> land
    land --> remove
    land --> primary
    pipeline -->|"asks a question only the person can answer"| person
```

## Parts

| Part | How it's set up now | Lives in |
| --- | --- | --- |
| Route guide | The agent reads the guide before writing, committing or merging | [route.md](../../skills/kata/references/route.md) |
| Home Manager install | Enabling programs.kata installs kata and appends its context after each enabled harness's own | [home-manager.nix](../../nix/home-manager.nix) |
| Start | A new branch is created from the latest default branch in its own worktree | [start.blood](../../src/start.blood) |
| Submit | A committed branch goes to No Mistakes with the person's request as intent | [submit.blood](../../src/submit.blood) |
| Pipeline | Review, tests, this manual, push, pull request and continuous checks form the run | [.no-mistakes.yaml](../../.no-mistakes.yaml) |
| Status | The current run, the pull request head and the land command are read back together | [status.blood](../../src/status.blood) |
| Land | The reviewed head merges only after the gate passes on that exact head | [land.blood](../../src/land.blood) |
| Remove | Worktree and branch go only when the merged pull request lacks nothing | [remove.blood](../../src/remove.blood) |

## Route guide

The route is chosen before the first write, so a change is never edited in the primary checkout.

- **What goes in:** the person's request and whether the session already sits in a linked worktree.
- **What comes out:** one of three routes, with a stack or an epic only when its conditions hold.
- **Who uses it:** every agent starting work, including subagents in their own worktrees.
- **What it relies on:** repository protection, which rejects direct pushes to the default branch.

## Home Manager install

Enabling kata in Home Manager both installs the command and tells enabled harnesses to use kata for delivery.

- **What goes in:** each enabled harness's existing lines context, where that harness offers a context option.
- **What comes out:** kata installed, its context appended after lines context in opencode, claude-code, codex and antigravity-cli, and after kiwari's interactive context.
- **Who uses it:** a harness the user enabled with a lines-valued context. A harness left disabled, or without the option, gets nothing appended.
- **What you can change:** the wording in `programs.kata.context`, exported as `homeManagerModules.default`. The read-only `programs.kata.skills` names the kata skill directory.
- **What it relies on:** that harness's Home Manager module being present. An empty context still installs kata but appends nothing.

## Start

Start gives the change a named branch in a separate working copy from the latest default branch.

- **What goes in:** a branch name, taken from the latest origin default branch.
- **What comes out:** a worktree where edits and commits cannot touch the primary checkout.
- **Who uses it:** the agent doing the work, and later commands that find the branch by name.
- **What it relies on:** a reachable origin, since the branch starts from origin's current state.

## Submit

Submit is the handoff point where Kata stops and the No Mistakes pipeline takes over.

- **What goes in:** a committed branch and the intent in the person's words.
- **What comes out:** one pipeline run that reviews the change and opens its pull request.
- **Who uses it:** the agent, which then reads every commit the pipeline adds.
- **What it relies on:** a repository already set up for No Mistakes, checked before anything runs.

## Status

Status is where the state of the work is read when a run pauses or a session resumes.

- **What goes in:** the live pipeline run and the pull request on GitHub.
- **What comes out:** the reviewed head, commits the local branch still lacks and the land command.
- **Who uses it:** the agent, and the person when they asked to review the change themselves.
- **What you can change:** nothing here, since status only reads and never changes state.

## Land

Land merges by default once the pipeline reports checks passed on the reviewed head.

- **What goes in:** the pull request number and the exact reviewed head.
- **What comes out:** one squashed merge, plus a removal command for each worktree and branch.
- **Who uses it:** the agent, unless the person asked to review or a question is still open.
- **What it relies on:** Kiwari's gate check passing on that head before GitHub merges it.

## Remove

Removal is deliberately the cautious end of the chain, because it deletes local copies.

- **What goes in:** a branch name and the merged head it should match.
- **What comes out:** the worktree and branch deleted, with their local configuration section.
- **Who uses it:** the agent, immediately after landing prints the removal commands.
- **What it relies on:** GitHub confirming a merged pull request with that exact head.

## Gaps

| Gap | What it costs you | A way to close it |
| --- | --- | --- |
| Path-valued harness context cannot also take kata's appended lines | For opencode, claude-code, codex or antigravity-cli, evaluation conflicts or the append is lost | Decide whether path contexts are unsupported, skipped, or served from separate files |

## When work stops

Work stops in named places, and each place is read back through the part that owns it.

- A question for the person pauses only that change's run, and the answer goes back to that run.
- An expired wait is not a failure, because submitting again without intent reattaches to the same run.
- A duplicate intent on the same commit is refused, since the running pipeline would ignore it.
- Removal names whatever the pull request lacks and keeps it, rather than deleting doubtful work.
- A failed removal leaves the branch in place and asks the person before anything is taken away.
