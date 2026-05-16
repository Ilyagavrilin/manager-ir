# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build

Requires Nix with flakes enabled.

```sh
nix build                  # build everything + run tests; binary at ./result/bin/manager-opt
nix develop                # drop into dev shell with clang, mlir-tblgen, cmake, ninja, just
just build                 # cmake + ninja inside nix develop
just test                  # run lit tests inside nix develop
```

Manual build inside `nix develop`:
```sh
mkdir -p build && cd build
cmake .. -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
ninja manager-opt
ninja check-manager-mlir   # run lit tests
```

Run a single test:
```sh
# From build dir:
bin/llvm/FileCheck ../test/Manager/synergy_fold.mlir
# Or via lit directly:
python -m lit test/Manager/synergy_fold.mlir -v
```

## Architecture

Three MLIR dialects model a satirical corporate software org. All are defined with ODS (TableGen `.td` files in `include/`) and implemented in `lib/`.

**Dialects:**
- `manager` — Hiring, meetings, roadmaps, pivots, sprints. Ops include region-based `sprint` and `roadmap` containers.
- `worker` — Individual contributors: `code`, `debug`, `caffeinate`, `burnout`, `vacation`. Caffeine is a typed resource (`worker.caffeine<mg>`) that affects productivity and bug rates.
- `jira` — Ticket lifecycle: `create_ticket`, `close_ticket`, `reopen_ticket`, `estimate`. Closed tickets that re-enter the pipeline get a `zombie` attribute.

**Passes** (`lib/Manager/Passes/`):
| Pass file | Flag | Type |
|-----------|------|------|
| `SynergyFolding.cpp` | `--synergy-fold` | Op folding (identity replacement) |
| `SprintRealism.cpp` | `--sprint-realism` | Rewrites story-point estimates (÷2, round to Fibonacci) |
| `BurnoutPrevention.cpp` | `--burnout-prevention` | Inserts `worker.vacation` when morale drops |
| `EliminateRedundantMeetings.cpp` | `--eliminate-redundant-meetings` | Pattern rewrite removing back-to-back meetings |
| `CoffeeSpeculativeBoost.cpp` | `--ffast-coffee` | Inserts `worker.caffeinate(200mg)` before every `worker.code` |
| `CaffeineToxicityAnalysis.cpp` | `--caffeine-toxicity` | Dataflow lattice; warns >400mg, errors >800mg |
| `DevCycleDetector.cpp` | `--dev-cycle-detect` | Tarjan SCC on the code→test→debug→ticket semantic graph |
| `MeetingOverheadAnalysis.cpp` | `--meeting-overhead` | Static ratio of meeting ops to productive ops |

**Tool** (`tools/manager-opt/`): `manager-opt` is the single optimizer binary. It registers all three dialects plus `func` and exposes three named pipeline presets: `audit`, `optimize`, and `chaos`.

**Tests** (`test/`): LIT `.mlir` files with `// RUN:` and `// CHECK:` directives using FileCheck. One file per pass, plus an integration test for the full pipeline.

**Demos** (`demos/`): Five standalone `.mlir` files exercising each dialect feature; `demo.sh` runs a four-step interactive pipeline walkthrough.

## Key ODS files

- `include/Manager/ManagerDialect.td` — Manager dialect ops, types, traits
- `include/Worker/WorkerDialect.td` — Worker dialect ops, caffeine type
- `include/Jira/JiraDialect.td` — Jira ticket ops, zombie attribute
- `include/Manager/ManagerPasses.td` — Pass definitions (generates boilerplate via `GEN_PASS_DEF_*`)

Adding a new pass: define it in `ManagerPasses.td`, implement in `lib/Manager/Passes/`, register in `PassRegistration.cpp`, and wire it up in `manager-opt.cpp` if it belongs in a preset.
