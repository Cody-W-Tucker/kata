Stack workflow (one pull request per layer, merged together). Keep going from layer to layer: do not ask whether to stack a task, and do not wait for a merge between layers.

1. Order the layers bottom to top so each layer builds only on the layers below it. Keep every layer small enough to review on its own.
2. Start the bottom layer with `kata start <branch>`, or use the harness's own worktree as the route describes, and each higher layer with `kata start <branch> --from <layer-below>`.
3. Layers can be built in parallel. To build a layer before the one below it exists, start it with `kata start <branch>` and give it its place later with `kata stack restack <layer-below>` in its worktree, or with `kata submit --base <layer-below>` when you submit it.
4. For a stack layer (not a task), give its worker these instructions: stay in your worktree, commit there, never submit, push or merge, run no tests or builds the pipeline runs, and report the diff and what you checked when done.
5. Read each finished layer's diff, then submit bottom to top. Run `kata submit` in a layer's worktree once the layer below it is pushed. Submit restacks the layer onto the layer below it and opens its pull request against that layer. When the restack conflicts, resolve it, run `git rebase --continue`, then re-run the same submit command with the same arguments (for example `kata submit --base <layer-below> '<intent>'`).
6. When the pipeline changes a lower layer, run `kata stack restack` in each layer above it, bottom up, and submit each again.
7. For cross-repo work, record a layer's dependency on an upstream merge with `kata stack pending <note>`; submit refuses that layer until `kata stack clear`.
8. `kata stack` shows the layers below and above the current branch and, when origin is on GitHub, every layer's open pull request bottom to top with its draft state, base and head. It marks a failed GitHub query `PR unknown`, never `no open PR`. `kata status` on the top layer prints the command that merges the whole stack.

`kata` prints the next step from these lines, filling in the names:

- `start`: {layer} is now a layer on {below}. Stack: {stack}. Layers merge together at the end, not one at a time. Submit each layer once the one below it is pushed; do not wait for a merge. If {layer} does not need {below}'s changes, start it without --from.
- `passed`: {layer} passed. Do not merge it yet: it merges with the layers above it. Next: submit {next} from {worktree}.
- `passed-below`: {layer} passed. Do not merge it yet: it merges with the layers above it, which are all submitted. Next: once {top} passes, run kata status in {worktree} for the command that merges the whole stack.
- `changed`: {layer} passed, but the layers above it were built on an older version. Do not merge it yet. Next: restack and submit again, bottom up: {above}.
- `top-passed`: {layer} passed and is the top layer. Once every layer below it has passed too, ask the person once to approve the whole stack, then run the kata land command above.
- `land-unsubmitted`: Nothing was merged: PR #{number} merges together with the layers above it: {above}. Next: submit {next} from {worktree}.
- `land-lower`: Nothing was merged: PR #{number} merges together with the layers above it: {above}. Next: run kata status in {worktree} for the command that merges the whole stack.
- `land-elsewhere`: Nothing was merged: PR #{number} merges together with the layers above it, starting with PR #{child}. Next: run kata status {child}, and follow it up to the top layer.
