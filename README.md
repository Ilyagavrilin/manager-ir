# Manager-MLIR: Corporate Dysfunction in SSA Form

Three MLIR dialects modeling software organizations as compiler IR.
Managers delegate. Workers code. Jira tickets reopen. The optimizer mostly removes the managers.

## Build

Requires [Nix](https://nixos.org/) with flakes enabled.

```sh
# Build everything (compiles + runs tests)
nix build

# The binary lands at:
./result/bin/manager-opt
```

## Dev shell

```sh
nix develop       # drops into a shell with clang, mlir-tblgen, cmake, ninja, just
just build        # cmake + ninja inside the shell
just test         # run lit tests
```

## Dialects

| Dialect     | Models                        |
|-------------|-------------------------------|
| `manager`   | hiring, meetings, roadmaps, sprints |
| `worker`    | coding, debugging, caffeine, burnout |
| `jira`      | tickets, estimates, zombie reopens  |

## Passes

| Pass                          | What it does |
|-------------------------------|--------------|
| `--synergy-fold`              | Eliminates `manager.synergize` (0 synergy applied) |
| `--sprint-realism`            | Divides story points by 2, rounds to Fibonacci |
| `--burnout-prevention`        | Inserts `worker.vacation` when morale drops below threshold |
| `--eliminate-redundant-meetings` | Merges back-to-back meetings with no intervening code |
| `--ffast-coffee`              | Speculatively injects caffeine before every `worker.code` |
| `--caffeine-toxicity`         | Warns when cumulative caffeine enters the danger zone |
| `--dev-cycle-detect`          | Finds infinite bug-fix loops (Tarjan SCC on semantic graph) |
| `--meeting-overhead`          | Computes meeting-to-productive-work ratio |

## Example

```sh
./result/bin/manager-opt demos/01_synergy.mlir --synergy-fold
./result/bin/manager-opt demos/02_coffee_chaos.mlir --ffast-coffee --caffeine-toxicity
./result/bin/manager-opt demos/05_burnout.mlir --burnout-prevention
```
