# Stack ordered layers

A stack splits ordered work into layers, each reviewed as its own pull request.
Every layer merges together at the end, so no layer lands on its own first.

```mermaid
flowchart TD
    bottom["Bottom layer starts from the default branch"]
    upper["Each higher layer starts from the layer below it"]
    order["Layers are submitted bottom to top"]
    pipelines["Each layer gets its own No Mistakes pipeline run"]
    restack["A changed lower layer sends higher layers back to restack"]
    prs["Each layer holds one pull request aimed at the layer below"]
    verify["GitHub Verify runs only on pull requests aimed at the default branch"]
    protect["Landing runs kiwari protect --passed on every reviewed head"]
    truth["Stack view reads every layer and its pull request state"]
    landall["Land merges the whole stack from the reviewed heads"]

    g1["GAP: upper layer pull requests get no Verify run"]:::gap
    classDef gap stroke:#d33,stroke-width:3px,color:#d33

    bottom --> upper
    upper --> order
    order --> pipelines
    pipelines --> prs
    pipelines --> restack
    restack --> order
    prs --> truth
    truth --> protect
    protect -->|"only when every head passes; a skipped Verify blocks landall"| landall
    prs -.-> g1
    g1 -.-> verify
    g1 -.-> protect

```

## Parts

| Part | How it's set up now | Lives in |
| --- | --- | --- |
| Layer start | Higher layers branch from the layer below, bottom from the default branch | [start.blood](../../src/start.blood) |
| Stack view and restack | Layers below and above are listed, and a layer rebases onto the one below | [stack.blood](../../src/stack.blood) |
| Layer submit | Each layer submits against its parent branch once the layer below is pushed | [submit.blood](../../src/submit.blood) |
| Stack guide | The agent's stacking rules live with the other delivery guides | [stack.md](../../skills/kata/references/stack.md) |
| Landing together | All reviewed heads merge as one stack, one squashed commit per layer, once protect --passed passes for every head | [land.blood](../../src/land.blood) |
| GitHub Verify | The reusable Kiwari workflow runs only when a pull request targets the default branch, so upper layers get no Verify run | [kiwari-pr.yml](../../.github/workflows/kiwari-pr.yml) |

## Layer start

Each layer builds only on the layers below it, so the order is fixed before work begins.

- **What goes in:** a layer name and, for higher layers, the layer below it.
- **What comes out:** a worktree branched from that lower layer, ready to build in parallel.
- **Who uses it:** the agent building each layer, which may work ahead of lower layers.
- **What you can change:** a layer's place, by restacking it onto a different layer below.

## Stack view and restack

The stack view is how a changed lower layer propagates upward without losing track.

- **What goes in:** the local layer graph and, on GitHub, every layer's open pull request.
- **What comes out:** the layers below and above, with restack and resubmit as the next step.
- **Who uses it:** the agent, whenever a lower layer's pipeline adds commits.
- **What it relies on:** GitHub answers, since a failed query is marked unknown, never absent.

## Layer submit

Layers submit bottom to top, each aimed at the branch of the layer below it.

- **What goes in:** a committed layer once the layer below it is already pushed.
- **What comes out:** restack onto the parent, then a pipeline run and a pull request per layer.
- **Who uses it:** the agent, which keeps moving upward without waiting for any merge.
- **What it relies on:** conflicts surfacing at submit, where they are resolved and resubmitted.

## Landing together

A stack lands only from its top layer, which is why lower layers refuse to merge alone.

- **What goes in:** every layer's pull request number and reviewed head, bottom to top.
- **What comes out:** all layers merged together, one squashed commit per layer.
- **Who uses it:** the agent once every layer has passed, or the person reviewing first.
- **What it relies on:** `kiwari protect --passed` passing for every reviewed head, and no pull request sitting above the top head when landing begins. An upper head whose Verify was skipped fails that check, even after its pipeline passes.

## Gaps

| Gap | What it costs you | A way to close it |
| --- | --- | --- |
| Upper layers get no GitHub Verify run | The whole stack cannot land: protect --passed fails on an upper reviewed head, even after its pipeline reports passed | Proposed in [issue 20](https://github.com/Cody-W-Tucker/kiwari/issues/20): run No Mistakes on each layer and verify the combined stack before merging; not implemented |

A pipeline pass is not enough to land.
Landing runs protect --passed on every reviewed head, and a head whose Verify was skipped fails that gate and blocks the whole stack.
