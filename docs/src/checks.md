# Check Kata itself

Kata is a Blood program built in Nix, so its own checks ride on the same machinery it ships.
The build refuses dead code and lint warnings, runs the tests and only then assembles the command.
Blood advice findings alone do not fail the build.

```mermaid
flowchart TD
    source["Blood sources and shell scripts"]
    bloodlint["Blood lint fails the build on dead code and warnings, not on advice alone"]
    tests["Blood tests run against the runner and usage lines"]
    extended["Kiwari lint covers bash, blood and nix sources"]
    shellcheck["Shellcheck covers the project's shell scripts"]
    docscheck["Docs check builds this manual and verifies its links"]
    formatting["Treefmt checks nix formatting in the flake checks"]
    lsp["Dev shell opens bash, blood and nix support; Blood also ships its native LSP"]
    build["Nix builds kata from the checked sources"]
    ci["Flake checks and the pipeline lint run the same gates"]

    source --> bloodlint
    source --> tests
    source --> extended
    source --> shellcheck
    source --> build
    bloodlint --> build
    tests --> build
    docscheck --> ci
    formatting --> ci
    extended --> ci
    shellcheck --> ci
    build --> ci
    lsp --> source
```

## Parts

| Part | How it's set up now | Lives in |
| --- | --- | --- |
| Build | Blood lint, tests and compile run inside the Nix build, guides copied alongside | [build.sh](../../build.sh) |
| Blood configuration | The lexicon check is on, enabling advice-level naming and style rules that do not fail the build | [blood-lint.json](../../blood-lint.json) |
| Tests | Two Blood tests cover usage lines and the runner's inherited output | [kata_tests.blood](../../src/kata_tests.blood) |
| Extended lint | Kiwari lint runs over bash, blood and nix in the flake checks | [kiwari.yml](../../checks/kiwari.yml) |
| Shell scripts | Shellcheck runs over tracked shell scripts outside the Blood sources | [lint.sh](../../scripts/lint.sh) |
| Flake checks | Build, docs, Kiwari lint and formatting are Nix checks over the whole tree | [flake.nix](../../flake.nix) |
| Manual build | This book is built and link-checked by the docs check | [book.toml](../../docs/book.toml) |
| Manual publishing | Pushes to the default branch touching docs publish this book to GitHub Pages | [docs.yml](../../.github/workflows/docs.yml) |

## Build

The build is the first gate, because nothing unchecked reaches the packaged command.

- **What goes in:** the Blood sources and the delivery guides under the kata skill.
- **What comes out:** the kata binary wrapped with its runtime tools and guide path.
- **Who uses it:** every installation, including the one running the checks themselves.
- **What it relies on:** Blood lint with dead code enabled, running before compile. Warnings and dead-code findings fail the build; advice alone does not.

## Tests

The tests are narrow on purpose, covering seams where help text and process running meet.

- **What goes in:** the command usage lines shared by help and error paths.
- **What comes out:** a failure at build time if those lines or the runner drift apart.
- **Who uses it:** the build, on every package and check run.
- **What it relies on:** Blood's own test runner, invoked in the offline build phase.

## Extended lint

Kiwari's lint is the project's extended pass beyond what Blood itself enforces.

- **What goes in:** bash, blood and nix sources across the repository.
- **What comes out:** findings in the flake's kiwari check, beside the build check.
- **Who uses it:** the pipeline lint step, which runs the flake checks before submitting.
- **What you can change:** which languages are covered, in its small configuration file.

## Manual publishing

The manual publishes from the default branch only, so proposals are checked without going live.

- **What goes in:** merges to the default branch that touch the docs tree or its workflow.
- **What comes out:** this book rebuilt on GitHub Pages, linked from the repository README.
- **Who uses it:** readers following an agent's work, and pull requests that only get checked.
- **What it relies on:** Pages being enabled for workflow deployments on the repository.

## Language support

The dev shell opens language support for the three languages Kata is written in.
Blood also ships its own native LSP, usable directly from an editor alongside that setup.

- **What goes in:** bash, blood and nix sources while a maintainer works.
- **What comes out:** diagnostics and references without leaving the shell setup.
- **Who uses it:** maintainers tracing a command before changing it.
- **What it relies on:** the Kiwari tools carried into the dev shell by Nix, and Blood's native LSP (`blood lsp --stdio`), which an editor can run directly.
