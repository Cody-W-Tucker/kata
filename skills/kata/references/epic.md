# Epic

An epic delivers a goal made of many tasks as one pull request from `epic/<epic>` into the default branch, built from task pull requests that merge into the integration branch as each task lands. The main agent is the orchestrator; each task goes to its own subagent.

## Orchestrator

1. Start the epic with `kata epic start <epic>`, where `<epic>` is lowercase-hyphenated. It creates `epic/<epic>` from the latest default branch and pushes it to origin.
2. Split the goal into tasks, each small enough for one subagent to own end to end. Start every task that can make useful progress in parallel. Agree on shared interfaces, name an owner for each and tell each subagent which tasks it needs for validation or landing. Coordinate overlapping changes as they emerge.
3. Brief each task's subagent with its task, its worktree command `kata start --epic <epic> <task>` (which creates `task/<epic>/<task>` from the latest `origin/epic/<epic>` with its own worktree and records the epic as its base), the instruction to submit and babysit its own run to landing, and the requirement to report what landed, what was verified and what is open.
4. Tell dependent subagents when their prerequisites land in `epic/<epic>` and resume any work that was waiting on them. The orchestrator is the only agent that talks to the person or touches the default branch: when a task brings an `ask-user` finding to it, relay that finding to the person and brief the person's answer back to the task, rather than answering it itself, apart from the exceptions in `submit.md` step 3.
5. Track the tasks with `kata epic status <epic>`, which lists each task's branch, pull request and state.
6. Decide the goal is met when every task the goal needs has landed in `epic/<epic>` and their work together delivers what the person asked for. Then run `kata epic submit <epic>`, adding `--review` when the person asked to review the epic, so the intent records that request and a later session waits too. If the person asks after the epic was submitted, make a commit (`git commit --allow-empty` works) and submit again with `--review`. It opens the one pull request from `epic/<epic>` into the default branch with the full pipeline, so lint runs here once; its intent lists every merged task's pull request and intent and states that decisions already answered on task pull requests, including roots and needs raised by review, are settled. If a run already covers the current commit, `kata epic submit` refuses and submits nothing: follow `submit.md` step 2 to reattach or submit a changed request.
7. Bring the epic pull request's `ask-user` findings to the person, apart from the exceptions in `submit.md` step 3. At checks-passed, land it as `submit.md` step 5 describes: merge by default, and wait only when a reason listed there applies.

## Subagent

Each subagent owns one task end to end, in its own worktree:

1. Work in the worktree `kata start --epic <epic> <task>` creates, and commit there. Report overlaps and missing prerequisites to the orchestrator. Keep working on unaffected parts and wait only when nothing useful remains.
2. When you can validate the task, run `kata submit` with its intent. If validation needs another task, first fetch and integrate the updated `origin/epic/<epic>` after that task lands. Submit runs the light steps (review, test, document, push, pr, ci) with the task's pull request targeting `epic/<epic>`; lint runs once, on the epic pull request. Repository checks still run on every task, so keep heavy work in lint.
3. Answer your run's fix pauses and read every commit the pipeline adds. Only the orchestrator talks to the person and touches the default branch: bring any `ask-user` finding to it, except the `test` pause `submit.md` step 3 allows. If a wait expires, reattach with `kata submit` and no arguments. Stay with the run until the task lands.
4. Confirm all prerequisites have landed with `kata epic status <epic>`. If any prerequisite landed after this branch was created and is not yet in your reviewed head, fetch and integrate the updated `origin/epic/<epic>` and validate against it. If integration changes your head, submit again and read any new pipeline commits. Once the current reviewed head, integrated with every landed prerequisite, reaches `checks-passed` and all prerequisites have landed, run the `kata land <PR> <sha>` command `kata status` prints. Tasks merge into `epic/<epic>` without asking the person.
5. Report what landed, what was verified and what is open.
