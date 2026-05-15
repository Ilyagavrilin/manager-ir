//===- ManagerPasses.td - Manager Passes Declaration --------*- tablegen -*-===//
//
// Pass declarations for all Manager-MLIR optimization and analysis passes.
// Each pass is a small, focused unit. Together they form the pipeline of doom.
//
//===----------------------------------------------------------------------===//

#ifndef MANAGER_PASSES_TD
#define MANAGER_PASSES_TD

include "mlir/Pass/PassBase.td"

// ── Analysis Passes ──────────────────────────────────────────────────────────

def DevCycleDetectorPass : Pass<"dev-cycle-detect", "mlir::ModuleOp"> {
  let summary = "Detect infinite development cycles (DevCycle™).";
  let description = [{
    Runs Tarjan's SCC algorithm over the operation dependency graph to find
    strongly connected components that represent eternal development cycles.

    The classic DevCycle™ is:
      worker.code → worker.test (fail) → worker.extract_bug
        → jira.create_ticket → jira.assign → worker.debug → (repeat)

    Severity:
    - Cycle length ≤ 6:  warning — "DevCycle™ detected. Consider vacation."
    - Cycle length > 6:  error   — "Your engineers are trapped. This is a crisis."
    - Pivot count ≥ 3:   note    — "The pivots are not helping."

    After detection, the pass annotates the cyclic ops with a `dev_cycle_id`
    attribute for downstream display and metric collection.
  }];

  let options = [
    Option<"maxCycleLength", "max-cycle-length", "int64_t", /*default=*/"6",
           "Maximum cycle length before escalating to error (default: 6)">,
    Option<"annotate", "annotate-cycles", "bool", /*default=*/"true",
           "Annotate cyclic ops with dev_cycle_id attribute">,
    Option<"suppressPivotNotes", "no-pivot-notes", "bool", /*default=*/"false",
           "Suppress the pivot frequency notes (they are accurate but depressing)">
  ];

  let statistics = [
    Statistic<"numCyclesFound", "dev-cycles",
              "Number of DevCycles™ detected in the module">,
    Statistic<"numZombieTickets", "zombie-tickets",
              "Tickets reopened >= 3 times (zombie status)">
  ];
}

def CaffeineToxicityAnalysisPass : Pass<"caffeine-toxicity", "mlir::ModuleOp"> {
  let summary = "Analyze caffeine levels across all workers.";
  let description = [{
    Forward dataflow analysis that tracks cumulative caffeine (mg) for each
    `worker.human` value through the program.

    Caffeine lattice:
    - ⊥  (bottom)  : 0mg, unknown
    - [0, 400)     : Safe zone. Green diagnostics.
    - [400, 800)   : Danger zone. Worker is fast but bugged.
                     Warning: "worker caffeinated beyond safe threshold."
    - [800, ∞)     : CHAOS. Worker emits `worker.rant` ops.
                     Error: "worker in chaos mode; remove coffee or add vacation."

    The pass is aware of `--ffast-coffee` and annotates its effects distinctly:
    "caffeine-toxicity: danger zone entered speculatively via --ffast-coffee."

    Statistics track peak caffeine per worker and the number of chaos events.
  }];

  let options = [
    Option<"safeThreshold", "safe-mg", "int64_t", /*default=*/"400",
           "Caffeine level (mg) above which warnings are emitted">,
    Option<"chaosThreshold", "chaos-mg", "int64_t", /*default=*/"800",
           "Caffeine level (mg) above which chaos errors are emitted">,
    Option<"trackRantPropagation", "track-rants", "bool", /*default=*/"true",
           "Track how worker.rant ops propagate morale loss to peers">
  ];

  let statistics = [
    Statistic<"numWorkersInDangerZone", "danger-zone-workers",
              "Workers whose caffeine exceeded the safe threshold">,
    Statistic<"numChaosEvents", "chaos-events",
              "Workers who entered chaos mode (>= chaos-mg caffeine)">
  ];
}

def MeetingOverheadAnalysisPass : Pass<"meeting-overhead", "mlir::ModuleOp"> {
  let summary = "Compute percentage of engineering time consumed by meetings.";
  let description = [{
    Walks all `manager.meeting` ops, sums (attendee_count × duration_minutes),
    and computes a ratio against the estimated productive operation count.

    Output thresholds:
    - < 20%  : note   — "Healthy meeting culture. Suspicious."
    - 20–40% : note   — "Typical overhead. Unfortunate."
    - 40–70% : warning — "Your engineers are mostly in meetings."
    - > 70%  : error   — "You don't have an engineering team. You have a meeting club."

    Also detects and reports:
    - Meetings with no agenda attribute (common)
    - Meetings scheduled immediately after another meeting (back-to-back torture)
    - `manager.sprint` regions where meeting time > 50% of sprint duration
  }];

  let options = [
    Option<"warnThresholdPct", "warn-pct", "double", /*default=*/"40.0",
           "Warning threshold: meeting overhead percentage (default: 40.0)">,
    Option<"errorThresholdPct", "error-pct", "double", /*default=*/"70.0",
           "Error threshold: meeting overhead percentage (default: 70.0)">
  ];

  let statistics = [
    Statistic<"totalMeetingMinutes", "total-meeting-minutes",
              "Total person-minutes consumed by meetings">,
    Statistic<"numAgendaless", "agendaess-meetings",
              "Meetings with no agenda (warning: these are the worst kind)">
  ];
}

// ── Optimization Passes ───────────────────────────────────────────────────────

def EliminateRedundantMeetingsPass : Pass<"eliminate-redundant-meetings", "mlir::ModuleOp"> {
  let summary = "Remove meetings that don't produce useful outcomes.";
  let description = [{
    Pattern-rewriting pass that eliminates `manager.meeting` ops that are
    provably useless:

    1. Meetings with > `max_productive_attendees` attendees: no decisions are
       made in groups this large; attendees are silently freed.
    2. `manager.meeting` ops with no uses of attendee time downstream
       (dead meeting elimination — DME).
    3. Back-to-back meetings: the second one starts before anyone has processed
       the first, so it is merged into the first (DME variant).

    Note: eliminated meetings still consume calendar time. This is modeled
    externally and not represented in IR. The human cost is real. The compiler
    cannot help with that.

    This pass uses the `PatternRewriter` framework with `RewritePattern`s.
  }];

  let options = [
    Option<"maxProductiveAttendees", "max-attendees", "int64_t", /*default=*/"5",
           "Meetings above this attendee count are eliminated (default: 5)">,
    Option<"eliminateBackToBack", "no-back-to-back", "bool", /*default=*/"true",
           "Also eliminate back-to-back meetings (merges into one)">
  ];

  let statistics = [
    Statistic<"numMeetingsEliminated", "meetings-eliminated",
              "Number of manager.meeting ops removed">,
    Statistic<"personMinutesSaved", "person-minutes-saved",
              "Total person-minutes freed by meeting elimination (theoretical)">
  ];
}

def CoffeeSpeculativeBoostPass : Pass<"ffast-coffee", "mlir::func::FuncOp"> {
  let summary = "Speculatively caffeinate workers before coding. Like -ffast-math.";
  let description = [{
    Inserts `worker.caffeinate` ops before every `worker.code` op to push workers
    into the 400–800mg caffeine zone for maximum (if unstable) productivity.

    This is the `manager.mlir` equivalent of `-ffast-math`: it breaks the caffeine
    safety contract in exchange for higher throughput. The following invariants
    are intentionally violated:
    - Caffeine level may exceed `SAFE_CAFFEINE_MG` (400mg)
    - Workers may enter the danger zone and introduce additional bugs
    - Chains of caffeination may accumulate to CHAOS levels (≥800mg)

    The pass emits a module-level note:
    "☕ --ffast-coffee enabled: results may include productivity gains,
     type errors, worker.rant emission, and strongly-worded Slack messages.
     Not suitable for production. (Neither is this codebase.)"

    The pass respects `manager.sprint` region boundaries: caffeination is only
    inserted within sprint regions (because that's when the pressure is highest).
  }];

  let options = [
    Option<"coffeeBoostMg", "boost-mg", "int64_t", /*default=*/"200",
           "Milligrams of caffeine to inject before each worker.code (default: 200)">,
    Option<"respectChaosLimit", "safe-chaos", "bool", /*default=*/"false",
           "Stop injecting if worker would exceed chaos threshold (default: false — we live dangerously)">
  ];

  let statistics = [
    Statistic<"numCaffeinationsInserted", "caffeinations-inserted",
              "Number of worker.caffeinate ops inserted">,
    Statistic<"numWorkersInducedToChaos", "chaos-induced",
              "Workers pushed into chaos mode by this pass">
  ];

  let dependentDialects = ["mlir::worker::WorkerDialect"];
}

def SynergyFoldingPass : Pass<"synergy-fold", "mlir::func::FuncOp"> {
  let summary = "Remove manager.synergize ops. Synergy is not real.";
  let description = [{
    Replaces all uses of `manager.synergize` results with the original input
    values. `manager.synergize` is already marked `Pure` and `hasFolder = 1`,
    so this pass just ensures the canonicalizer runs on it.

    More precisely: this pass is a one-line wrapper around `applyPatternsAndFoldGreedily`
    with the synergize fold pattern registered. It exists as a named pass so you
    can observe its effects:

    ```
    // Before:
    %s:2 = manager.synergize(%alice, %bob) : ...
    use(%s#0)
    use(%s#1)

    // After --synergy-fold:
    use(%alice)
    use(%bob)
    // %s:2 deleted. 0 synergy was applied. Accurate.
    ```

    The pass emits one note per eliminated synergize: "synergy-fold: removed
    manager.synergize — no practical effect observed (expected)."
  }];

  let statistics = [
    Statistic<"numSynergizeOpsRemoved", "synergize-removed",
              "Number of manager.synergize ops removed (all of them)">
  ];
}

def SprintRealismPass : Pass<"sprint-realism", "mlir::ModuleOp"> {
  let summary = "Adjust story point estimates to reflect reality.";
  let description = [{
    Divides all `jira.estimate` story point values by `realism_factor` (default: 2.0)
    and rounds to the nearest Fibonacci number. Also:

    - Annotates `manager.roadmap` promises with confidence scores that decay
      per quarter: Q1=70%, Q2=40%, Q3=20%, Q4=5%.
    - Warns when total sprint story points exceed 80% of capacity after adjustment.
    - Notes on each adjusted estimate: "sprint-realism: was {X}pts, now {Y}pts."

    This pass does not improve the actual situation. It improves the accuracy
    of the IR's self-description, which is philosophically valuable.
  }];

  let options = [
    Option<"realismFactor", "realism-factor", "double", /*default=*/"2.0",
           "Divide estimates by this factor (default: 2.0, because teams are optimists)">,
    Option<"emitPerEstimateNotes", "verbose-realism", "bool", /*default=*/"false",
           "Emit a note for each adjusted estimate (noisy but educational)">
  ];

  let statistics = [
    Statistic<"numEstimatesAdjusted", "estimates-adjusted",
              "Number of jira.estimate ops whose values were adjusted">,
    Statistic<"totalPointsRemoved", "story-points-removed",
              "Total story points removed by the realism adjustment">
  ];

  let dependentDialects = ["mlir::jira::JiraDialect"];
}

def BurnoutPreventionPass : Pass<"burnout-prevention", "mlir::ModuleOp"> {
  let summary = "Insert vacation ops to prevent worker burnout.";
  let description = [{
    Analyzes worker morale drain across the program and inserts `worker.vacation`
    ops at safe points (between sprints, after high-drain op sequences) to keep
    workers below the burnout threshold.

    Morale drain model:
    - `worker.code`:         -2 morale
    - `worker.debug`:        -3 morale  (more demoralizing than coding)
    - `worker.code_review`:  -1 morale  (if approving); -2 morale (if rejecting)
    - `manager.meeting`:     -3 morale  (per meeting, regardless of duration)
    - `worker.caffeinate`:   +0 morale  (caffeine is not happiness)
    - `worker.vacation`:    +15 morale  (finally)

    Workers start at 100 morale. Below 20, `burnout` is imminent. The pass
    inserts vacations when projected morale < 30.

    Vacations are only inserted outside `manager.sprint` regions, because that's
    the rule. The pass will note when it cannot insert a vacation due to sprint
    constraints and the worker's morale is critically low.
  }];

  let options = [
    Option<"burnoutThreshold", "burnout-threshold", "int64_t", /*default=*/"20",
           "Morale level below which burnout is predicted (default: 20)">,
    Option<"vacationDays", "vacation-days", "int64_t", /*default=*/"5",
           "Days of vacation to insert per intervention (default: 5)">
  ];

  let statistics = [
    Statistic<"numVacationsInserted", "vacations-inserted",
              "Number of worker.vacation ops inserted">,
    Statistic<"numBurnoutsAvoided", "burnouts-avoided",
              "Estimated burnouts prevented by this pass">
  ];

  let dependentDialects = ["mlir::worker::WorkerDialect"];
}

#endif // MANAGER_PASSES_TD
