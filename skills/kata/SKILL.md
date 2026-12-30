---
name: kata
description: Use before writing any repository file (including in a worktree or as a subagent) to choose the delivery route, before any commit, merge or push, whenever work is made of many tasks or crosses repositories (an epic) or splits into stacked pull requests, when the person adds to work whose pull request is still open, and when submitting, monitoring or landing a change through kata submit.
disable-model-invocation: false
---

# Kata

Choose the route before the first write, commit, push or merge, deliver goals with many tasks as an epic, split ordered layers into stacked pull requests, and carry each change through review and merge.
`kata guide [route|epic|stack|submit]` prints these guides from this skill.

## Route

Read [route](./references/route.md) before writing any repository file, committing, pushing or merging, including in a worktree or as a subagent.
Never edit the primary checkout: every change reaches the default branch through a pull request.

## Epic

Read [epic](./references/epic.md) for a goal with many tasks or repositories: you are the orchestrator, and each task goes to its own subagent.

## Stack

Read [stack](./references/stack.md) only when the person asks for separately reviewed, ordered layers, when the person adds to work whose pull request is still open (and is not a task), or when a layer needs restacking.

## Submit

Read [submit](./references/submit.md) when a committed branch is ready to submit, or when checking on, reattaching to, or landing a pull request, task or stack.
