# Manager-MLIR: A Corporate Satire in Compiler Infrastructure

> *"What if we put the entire software development lifecycle into SSA form?"*
> — Someone who has attended too many standups

## Overview

**Manager-MLIR** is an MLIR-based framework that faithfully models the modern software
company. It exposes three dialects: `manager`, `worker`, and `jira`. Together they can
represent, analyze, and *optimize* (results may vary) the entire engineering organization.

The project demonstrates every major MLIR feature through the lens of corporate dysfunction:
regions model sprint boundaries, data-flow analysis tracks caffeine poisoning, cycle
detection finds the eternal bug-ticket-debug loop, and a speculative optimization pass
gives workers more coffee than is medically advisable.

---

## Dialects

### 1. `manager` — The Orchestration Layer

The `manager` dialect represents high-level managerial operations. It sits at the top of
the dialect hierarchy and is the entry point for all optimization pipelines.

**Philosophy**: Manager ops are often pure side-effect-free no-ops (see: `synergize`,
`meeting`) or destructive resets of all prior work (see: `pivot`). The optimizer knows this.

#### Types

| Type | Description |
|------|-------------|
| `manager.employee<role>` | An employee. Role is `junior\|mid\|senior\|staff\|principal\|distinguished\|fellow`. The last two exist in theory. |
| `manager.strategy` | Current company strategy. Half-life: one quarter. |
| `manager.budget` | Money. Always less than expected. |
| `manager.deliverable` | Something that was delivered. Rare type. |

#### Operations

| Op | Signature | Description |
|----|-----------|-------------|
| `manager.hire` | `(budget, role_attr) → employee` | Allocates a new employee. May fail if headcount freeze is in effect. |
| `manager.delegate` | `(employee, task) → promise` | Assigns a task. Returns a `promise` — semantics TBD. |
| `manager.meeting` | `(employees...) → ()` | Consumes time from all attendees. Produces nothing. Has `NoSideEffect` when >5 attendees (they zone out). |
| `manager.synergize` | `(employees...) → employees...` | Applies synergy. Folds to identity. The optimizer knows. |
| `manager.pivot` | `(strategy) → strategy` | Pivots the strategy. Invalidates all in-flight `promise` values. |
| `manager.quarterly_review` | `(employee) → i64` | Returns performance rating 1–5. Unrelated to actual work done. |
| `manager.sprint` | `{ body }` | Region-based op. Contains a sprint worth of work ops. Has `IsolatedFromAbove`. |
| `manager.roadmap` | `(strategy, i64 quarters) → deliverable[]` | Produces a list of deliverables. Accuracy decreases linearly with `quarters`. |

#### Traits & Interfaces
- `manager.meeting` implements `TimeConsumingInterface`
- `manager.sprint` implements `ProductivityContainerInterface`
- `manager.hire` is `IsolatedFromAbove` — HR doesn't care about context

---

### 2. `worker` — The Implementation Layer

The `worker` dialect models individual contributors. Workers are the SSA values that
actually produce results. They run on coffee. This is a problem.

**The Coffee Model**: Each worker has an implicit `caffeine_level` attribute tracked by the
`CaffeineToxicityAnalysis` pass. Caffeine increases productivity linearly until it doesn't.

```
Caffeine (mg) | Effect
--------------+------------------------------------------
0 – 100       | Sleepy. productivity *= 0.6
100 – 400     | Optimal zone. productivity *= 1.0
400 – 800     | Jittery but fast. productivity *= 1.3, bug_rate *= 2.0
800+          | CHAOS. Worker emits `worker.rant` ops uncontrollably.
```

**The `--ffast-coffee` flag**: The `CoffeeSpeculativeBoostPass` inserts `worker.caffeinate`
before every `worker.code` op to push workers into the 400–800mg zone. Fast, like
`-ffast-math`. Correct? That's for QA to decide.

#### Types

| Type | Description |
|------|-------------|
| `worker.human<skill_level>` | A human. Skill levels: `intern\|junior\|mid\|senior\|staff`. Each maps to a base productivity integer. |
| `worker.commit` | A git commit. May or may not compile. |
| `worker.bug` | A bug. Tragically common. |
| `worker.caffeine<mg: i64>` | Caffeine value type. Parametrized by milligrams. |
| `worker.test_result<passed: bool>` | Result of a test run. |

#### Operations

| Op | Signature | Description |
|----|-----------|-------------|
| `worker.code` | `(human, task) → commit` | Write code. Quality inversely proportional to deadline proximity. |
| `worker.test` | `(commit) → test_result` | Run tests. Returns `test_result<true>` optimistically. |
| `worker.debug` | `(commit, bug) → commit` | Fix a bug. May introduce two more (see: DevCycle). |
| `worker.caffeinate` | `(human, caffeine) → human` | Add caffeine. Returns same human but more energized. |
| `worker.slack` | `(human) → human` | Browse Slack. Human unchanged but time passes. |
| `worker.code_review` | `(commit, human) → commit` | Code review. Produces comments, sometimes also approved commit. |
| `worker.burnout` | `(human) → ()` | Terminal op. Worker is done. No results. |
| `worker.vacation` | `(human, i64 days) → human` | Restores morale. Blocked by sprint ops. |
| `worker.rant` | `(human) → ()` | Produced by over-caffeinated workers. Side effect: lowers team morale. |

---

### 3. `jira` — The Bureaucratic Layer

The `jira` dialect models task tracking. Tickets flow through states; sprints get
overcommitted; estimates bear no relationship to reality.

**The Eternal Cycle**: `jira.create_ticket` → `jira.close_ticket` → `jira.reopen_ticket`.
The `DevCycleDetector` analysis identifies this pattern and names it a **DevCycle™**.
After 3 reopen cycles, the ticket gets the `zombie` attribute set to `true`.

#### Types

| Type | Description |
|------|-------------|
| `jira.ticket<priority>` | A ticket. Priority: `blocker\|critical\|major\|minor\|trivial\|nice_to_have`. Nice-to-have tickets have theoretical existence only. |
| `jira.sprint` | A sprint. Contains `capacity` (story points) and `committed` (always > capacity). |
| `jira.story_points` | An estimate. Measured in fibonacci numbers because reality is non-linear. |

#### Operations

| Op | Signature | Description |
|----|-----------|-------------|
| `jira.create_ticket` | `(title_attr, priority_attr, assignee) → ticket` | Create a ticket. The first step of eternal suffering. |
| `jira.close_ticket` | `(ticket) → closed_ticket` | Close a ticket. Optimistically. |
| `jira.reopen_ticket` | `(closed_ticket, reason_attr) → ticket` | Reopen because it wasn't actually fixed. Increments `reopen_count`. |
| `jira.estimate` | `(task) → story_points` | Estimate effort. The `SprintRealismPass` will divide this by 2 later. |
| `jira.assign` | `(ticket, employee) → ticket` | Assign ticket. Employee's morale -= 1. |
| `jira.blame` | `(commit, bug) → employee` | Find who to blame. Uses `git blame` semantics. |
| `jira.sprint_start` | `(tickets...) → sprint` | Start a sprint. Capacity is always exceeded. |
| `jira.sprint_overcommit` | `(sprint, ticket) → sprint` | Add "just one more ticket." `verifier` warns after 3 calls. |
| `jira.sprint_end` | `(sprint) → (completed[], carried_over[])` | End sprint. `carried_over` is never empty. |

---

## Analysis Passes

### `--dev-cycle-detect`
**DevCycleDetector** — finds the infinite development cycle.

Uses MLIR's `SCC` (Strongly Connected Component) iterator over the operation dependency
graph. When it finds a cycle involving `worker.code → worker.test → jira.create_ticket →
jira.assign → worker.debug → worker.code`, it emits:

```
warning: DevCycle™ detected — programmer trapped in eternal loop of suffering
  note: cycle length: 6 ops
  note: estimated escape time: never
  note: consider: worker.vacation
```

Cycles of length > 10 are escalated to errors.

### `--caffeine-toxicity`
**CaffeineToxicityAnalysis** — forward DataFlow analysis.

Tracks `caffeine_level` as a lattice value through the program. Lattice:
- `⊥` = Unknown (0mg)
- Concrete values with ranges
- `⊤` = CHAOS (unbounded, post-madness)

Emits warnings at >400mg, errors at >800mg. The `--ffast-coffee` pass deliberately
pushes workers to the 400–800mg "danger zone" and notes this in diagnostics.

### `--meeting-overhead`
**MeetingOverheadAnalysis** — static analysis, counts ops.

Walks all `manager.meeting` ops, sums attendee counts × estimated duration, computes
ratio to productive ops. Emits:

```
note: meeting overhead: 73% of all operations
warning: your engineers are not engineering
```

---

## Optimization Passes

### `--eliminate-redundant-meetings`
**EliminateRedundantMeetings** — pattern-rewriting pass.

`manager.meeting` with >5 attendees is rewritten to nothing. The semantics are preserved:
attendees lose the time regardless, but at least MLIR doesn't have to represent it.

Pattern:
```mlir
// Before
manager.meeting(%e1, %e2, %e3, %e4, %e5, %e6) : (employee×6) → ()

// After (attendees lose 1 hour of their lives regardless; this is modeled externally)
// [op deleted]
```

### `--ffast-coffee` (CoffeeSpeculativeBoostPass)
Like `-ffast-math` for your engineers. Inserts `worker.caffeinate` with 200mg before
every `worker.code`. Results: faster, buggier, occasionally unhinged.

```mlir
// Before
%commit = worker.code(%alice, %task) : (human<senior>, task) → commit

// After --ffast-coffee
%coffee = worker.caffeine(200 : i64)
%alice_wired = worker.caffeinate(%alice, %coffee) : (human<senior>, caffeine) → human<senior>
%commit = worker.code(%alice_wired, %task) : (human<senior>, task) → commit
```

**Warning in diagnostics**: "☕ ffast-coffee enabled: results may include performance
improvements, type errors, and strongly-worded Slack messages"

### `--synergy-fold` (SynergyFoldingPass)
`manager.synergize` folds to identity. No-op elimination. The ultimate insult.

```mlir
// Before
%synergized = manager.synergize(%team) : (employee[]) → employee[]

// After
// %synergized = %team  (replaced with original value; 0 synergy was achieved)
```

### `--sprint-realism` (SprintRealismPass)
Divides all `jira.estimate` story point values by 2 to account for meetings, Slack,
unexpected production incidents, and the heat death of the universe.

---

## Interfaces

### `ProductivityInterface`
```cpp
// Implemented by worker ops that produce something
interface ProductivityInterface {
  int64_t getProductivityScore();  // 0–100
  bool     isActuallyWorking();    // shocking how often this is false
}
```

### `BurnoutRiskInterface`
```cpp
// Implemented by worker ops that consume morale
interface BurnoutRiskInterface {
  float  getBurnoutRiskDelta();    // morale change per execution
  bool   requiresVacationAfter();  // some ops are just that bad
}
```

### `TimeConsumingInterface`
```cpp
// Implemented by ops that consume calendar time without producing value
interface TimeConsumingInterface {
  int64_t getMinutesConsumed();    // for MeetingOverheadAnalysis
}
```

---

## Example MLIR Program

```mlir
// The classic sprint from hell
module {
  func.func @sprint_from_hell() {
    %budget  = manager.budget(100000 : i64)
    %alice   = manager.hire(%budget) {role = "senior"} : (budget) → employee<senior>
    %bob     = manager.hire(%budget) {role = "junior"} : (budget) → employee<junior>

    // Synergy! (folds to nothing)
    %team    = manager.synergize(%alice, %bob) : (employee<senior>, employee<junior>) → employee[]

    manager.sprint {
      // Bob gets caffeinated (speculatively, if --ffast-coffee)
      %coffee  = worker.caffeine(150 : i64)
      %bob_ok  = worker.caffeinate(%bob, %coffee) : (human<junior>, caffeine) → human<junior>

      // Bob writes code
      %task    = jira.create_ticket {title = "Fix the bug", priority = "blocker"}
                   : () → ticket<blocker>
      %task_a  = jira.assign(%task, %bob_ok) : (ticket<blocker>, human<junior>) → ticket<blocker>
      %pts     = jira.estimate(%task_a) : (ticket<blocker>) → story_points  // returns 3
      %commit  = worker.code(%bob_ok, %task_a) : (human<junior>, ticket<blocker>) → commit
      %result  = worker.test(%commit) : (commit) → test_result<false>  // uh oh

      // DevCycle begins...
      %bug     = worker.bug(%result) : (test_result<false>) → bug
      %ticket2 = jira.create_ticket {title = "Bob's fix broke prod", priority = "critical"}
                   : () → ticket<critical>
      %t2a     = jira.assign(%ticket2, %alice) : (ticket<critical>, human<senior>) → ticket<critical>
      %fixed   = worker.debug(%commit, %bug) : (commit, bug) → commit
      // ... and round we go

      // Meanwhile: a meeting
      manager.meeting(%alice, %bob_ok, %cto, %cpo, %scrum_master, %stakeholder)
        : (employee<senior>, human<junior>, employee<fellow>, employee<staff>,
           employee<mid>, employee<mid>) → ()
      // (eliminated by --eliminate-redundant-meetings since 6 > 5)
    }

    // Quarterly review ignores all of the above
    %rating = manager.quarterly_review(%bob_ok) : (human<junior>) → i64  // returns 3
    return
  }
}
```

---

## Build Instructions

```bash
# Enter the development environment
nix develop

# Configure and build
mkdir -p build && cd build
cmake .. -G Ninja \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_C_COMPILER=clang \
  -DCMAKE_CXX_COMPILER=clang++

ninja manager-opt

# Run the optimizer
./tools/manager-opt/manager-opt \
  --dev-cycle-detect \
  --caffeine-toxicity \
  --ffast-coffee \
  --synergy-fold \
  --eliminate-redundant-meetings \
  ../test/Manager/sprint_from_hell.mlir
```

---

## What This Demonstrates (Seriously Now)

| MLIR Feature | Where Used |
|---|---|
| ODS op/type/pass definitions | All `.td` files |
| Custom parametrized types | `worker.caffeine<mg>`, `jira.ticket<priority>`, `worker.human<skill>` |
| Op interfaces | `ProductivityInterface`, `BurnoutRiskInterface` |
| Op traits | `Pure`, `IsolatedFromAbove`, `HasRecursiveMemoryEffects` |
| Region-based ops | `manager.sprint { body }` |
| Custom verifiers | Sprint overcommit, caffeine chaos |
| DataFlow analysis | `CaffeineToxicityAnalysis` |
| SCC cycle detection | `DevCycleDetector` |
| Pattern rewriting | `EliminateRedundantMeetings` |
| Op folding | `SynergyFoldingPass` |
| Pass pipeline | `manager-opt.cpp` pipeline setup |
| Diagnostic infra | All passes emit rich diagnostics |
| Assembly format | Custom `assemblyFormat` on all ops |
