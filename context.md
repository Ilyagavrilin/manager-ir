# Manager-MLIR Project Context

## Status: COMPLETE (Phase 2)
All dialects, all 8 passes, and all tests implemented. Ready to build.

## Project Vision
A satirical MLIR project modeling corporate software development. Three dialects form a
complete pipeline: Manager orchestrates Workers who file Jira tickets, creating an
infinite cycle of suffering — er, productivity.

## Build
```bash
nix develop
mkdir -p build && cd build
cmake .. -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++
ninja manager-opt
# Run the demo:
cd .. && ./demo.sh build
# Run tests:
ninja check-manager-mlir
```

## Dialect Inventory

### `manager` dialect — `::mlir::manager`
Types: `employee<role>`, `budget`, `strategy<rev>`, `promise<due,confidence>`, `deliverable`
Ops: `hire`, `delegate`, `meeting`, `synergize`, `pivot`, `quarterly_review`, `sprint`, `sprint_end`, `roadmap`
Key traits: `synergize` is `Pure` + `hasFolder=1` (folds to identity)
             `sprint` is `IsolatedFromAbove` + `HasRecursiveMemoryEffects` + region-based

### `worker` dialect — `::mlir::worker`
Types: `human<skill>`, `commit`, `bug<severity>`, `test_result<pass|fail>`, `caffeine<mg>`
       `test_result` has `hasCustomAssemblyFormat=1` — prints "pass"/"fail"
Ops: `code`, `test`, `debug`, `extract_bug`, `caffeinate`, `caffeine_dose`, `slack`, `code_review`, `burnout`, `vacation`, `rant`
Extra methods: `HumanType::baseProductivity()`, `HumanType::bugIntroductionRate()`

### `jira` dialect — `::mlir::jira`
Types: `ticket<priority>`, `sprint<cap,#num>`, `story_points<Npts>`, `closed_ticket<priority,reopen_count>`
       `StoryPointsType::isFibonacci(n)` — enforced by EstimateOp verifier
Ops: `create_ticket`, `assign`, `close_ticket`, `reopen_ticket`, `estimate`, `blame`, `sprint_start`, `sprint_overcommit`, `sprint_end`

## 8 Passes (all in lib/Manager/Passes/)

### Analysis
1. **DevCycleDetector** (`--dev-cycle-detect`, ModuleOp)
   - Manual Tarjan SCC over semantic op dependency graph
   - CycleKind enum: BugFix / ReviewLoop / ZombieLoop / Meeting / Unknown
   - Options: maxCycleLength(6), annotate(true), suppressPivotNotes(false)
   - Stats: numCyclesFound, numZombieTickets

2. **CaffeineToxicityAnalysis** (`--caffeine-toxicity`, ModuleOp)
   - Forward walk with DenseMap<Value, CaffeineState>
   - CaffeineState lattice: Unknown → Safe → Danger (≥400mg) → Chaos (≥800mg)
   - Options: safeThreshold(400), chaosThreshold(800), trackRantPropagation(true)
   - Marks ffast_coffee_induced ops specially

3. **MeetingOverheadAnalysis** (`--meeting-overhead`, ModuleOp)
   - Counts personMinutes vs productiveOps * 60min
   - Detects back-to-back meetings (no productive op between)
   - Options: warnThresholdPct(40.0), errorThresholdPct(70.0)

### Optimization
4. **EliminateRedundantMeetings** (`--eliminate-redundant-meetings`, ModuleOp)
   - PatternRewriter with 3 patterns: LargeGroup, BackToBack, Empty
   - Uses `applyPatternsAndFoldGreedily`
   - Options: maxProductiveAttendees(5), eliminateBackToBack(true)

5. **CoffeeSpeculativeBoost** (`--ffast-coffee`, FuncOp)
   - Inserts `caffeine_dose` + `caffeinate` before every `worker.code`
   - Marks inserted ops with `ffast_coffee_induced` attr
   - Rewires `codeOp.getWorkerMutable().assign(caffeinated)`
   - Options: coffeeBoostMg(200), respectChaosLimit(false)

6. **SynergyFolding** (`--synergy-fold`, FuncOp)
   - Pattern replaces synergize results with inputs
   - Uses `rewriter.replaceOp(synOp, synOp.getEmployees())`

7. **SprintRealism** (`--sprint-realism`, ModuleOp)
   - Pattern rewrites jira.estimate: pts → nearestFibonacci(pts / factor)
   - Annotates roadmap with per-quarter confidence (70/40/20/5%)
   - Options: realismFactor(2.0), emitPerEstimateNotes(false)

8. **BurnoutPrevention** (`--burnout-prevention`, ModuleOp)
   - Morale delta table: code=-2, debug=-3, meeting=-3, slack=+1, vacation=+15
   - Inserts `worker.vacation` before at-risk ops (outside sprint regions)
   - Rewires forward uses via `use->set(restedWorker)`
   - Options: burnoutThreshold(20), vacationDays(5)

## Pipeline Presets (in manager-opt.cpp)
- `--audit`    = dev-cycle-detect + caffeine-toxicity + meeting-overhead
- `--optimize` = synergy-fold + eliminate-redundant-meetings + sprint-realism + burnout-prevention
- `--chaos`    = optimize + ffast-coffee + caffeine-toxicity

## Tests
- `test/Worker/caffeinate.mlir`       — caffeine toxicity thresholds
- `test/Manager/dev_cycle.mlir`       — all three cycle kinds
- `test/Manager/synergy_fold.mlir`    — synergy elimination (nested)
- `test/Manager/meetings.mlir`        — overhead analysis + elimination
- `test/Jira/sprint_realism.mlir`     — story point adjustment + roadmap confidence
- `test/Manager/burnout.mlir`         — morale tracking + vacation insertion
- `test/Manager/full_pipeline.mlir`   — all 8 passes on the "Sprint from Hell"
- `demo.sh`                           — interactive 4-step demo script

## Key Implementation Notes

### Pass base class pattern (MLIR 18)
```cpp
// In header (ManagerPasses.h):
#define GEN_PASS_DECL
#include "Manager/ManagerPasses.h.inc"

// In each pass .cpp:
#define GEN_PASS_DEF_DEVCYCLEDETECTORPASS
#include "Manager/ManagerPasses.h.inc"

struct DevCycleDetectorPass
    : public mlir::manager::impl::DevCycleDetectorPassBase<DevCycleDetectorPass> {
  void runOnOperation() override { ... }
};
```

### Dialect initialization pattern
```cpp
// In *Dialect.cpp:
#include "Foo/FooEnums.cpp.inc"
#define GET_TYPEDEF_CLASSES
#include "Foo/FooTypes.cpp.inc"
#define GET_OP_CLASSES
#include "Foo/FooOps.cpp.inc"
#include "Foo/FooDialect.cpp.inc"

void FooDialect::initialize() {
  addTypes<#define GET_TYPEDEF_LIST \n #include "Foo/FooTypes.cpp.inc">();
  addOperations<#define GET_OP_LIST \n #include "Foo/FooOps.cpp.inc">();
}
```

### Operand rewiring (used in ffast-coffee)
```cpp
codeOp.getWorkerMutable().assign(caffeinated);
```

### Erasing ops safely (used in meeting elimination)
```cpp
rewriter.eraseOp(meetingOp); // inside matchAndRewrite
```
