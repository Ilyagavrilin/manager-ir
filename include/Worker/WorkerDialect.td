//===- WorkerDialect.td - Worker Dialect Definition ---------*- tablegen -*-===//
//
// The Worker dialect: individual contributors doing actual work.
// They run on coffee. This is both their strength and their downfall.
//
//===----------------------------------------------------------------------===//

#ifndef WORKER_DIALECT_TD
#define WORKER_DIALECT_TD

include "mlir/IR/OpBase.td"
include "mlir/IR/AttrTypeBase.td"
include "mlir/Interfaces/SideEffectInterfaces.td"
include "mlir/Interfaces/InferTypeOpInterface.td"

// ── Dialect ─────────────────────────────────────────────────────────────────

def Worker_Dialect : Dialect {
  let name = "worker";
  let cppNamespace = "::mlir::worker";
  let summary = "The Worker dialect: the humans who actually ship things.";
  let description = [{
    The `worker` dialect models individual contributors (ICs) — engineers,
    designers, QA engineers, and others who produce the actual value. Workers are
    SSA values with associated skill levels and caffeine states.

    ### The Caffeine Model

    Workers run on coffee. Caffeine level is tracked as a lattice by the
    `CaffeineToxicityAnalysis` pass. The safe range is 0–400mg. Above that:
    - 400–800mg: "danger zone" — worker is fast but introduces bugs
    - 800mg+:    "chaos mode" — worker emits `worker.rant` ops; analysis error

    The `--ffast-coffee` flag speculatively inserts caffeination before every
    `worker.code` op, targeting the 400–800mg zone. Fast. Dangerous. Fun.

    ### The Burnout Model

    Each non-`Pure` worker op reduces worker morale by a small amount. When morale
    reaches 0, the worker emits a `worker.burnout` op and becomes unusable. The
    `BurnoutPreventionPass` inserts `worker.vacation` checkpoints to prevent this.

    ### Skill Levels

    Skill level affects base productivity and bug introduction rate:
    | Level   | Productivity | Bug rate |
    |---------|-------------|----------|
    | intern  | 20          | 60%      |
    | junior  | 40          | 40%      |
    | mid     | 60          | 25%      |
    | senior  | 80          | 15%      |
    | staff   | 90          | 10%      |
  }];

  let useDefaultTypePrinterParser = 1;
  let useDefaultAttributePrinterParser = 1;
}

// ── Base classes ─────────────────────────────────────────────────────────────

class Worker_Op<string mnemonic, list<Trait> traits = []>
    : Op<Worker_Dialect, mnemonic, traits>;

class Worker_Type<string name, string typeMnemonic, list<Trait> traits = []>
    : TypeDef<Worker_Dialect, name, traits> {
  let mnemonic = typeMnemonic;
}

// ── Enums ────────────────────────────────────────────────────────────────────

def Worker_SkillLevelEnum : I32EnumAttr<"SkillLevel",
    "Technical skill level of a worker.", [
  I32EnumAttrCase<"Intern",  0, "intern">,
  I32EnumAttrCase<"Junior",  1, "junior">,
  I32EnumAttrCase<"Mid",     2, "mid">,
  I32EnumAttrCase<"Senior",  3, "senior">,
  I32EnumAttrCase<"Staff",   4, "staff">
]> {
  let cppNamespace = "::mlir::worker";
  let genSpecializedAttr = 0;
}

def Worker_BugSeverityEnum : I32EnumAttr<"BugSeverity",
    "How bad the bug is, roughly.", [
  I32EnumAttrCase<"Cosmetic",     0, "cosmetic">,
  I32EnumAttrCase<"Minor",        1, "minor">,
  I32EnumAttrCase<"Major",        2, "major">,
  I32EnumAttrCase<"DataLoss",     3, "data_loss">,
  // "The site is down and the CEO is calling" severity
  I32EnumAttrCase<"ProdDown",     4, "prod_down">
]> {
  let cppNamespace = "::mlir::worker";
  let genSpecializedAttr = 0;
}

// ── Types ────────────────────────────────────────────────────────────────────

def Worker_HumanType : Worker_Type<"Human", "human"> {
  let summary = "A human worker. Parametrized by skill level.";
  let description = [{
    Represents a single human worker in the IR. The `skill` parameter is a
    static property; dynamic properties like morale and caffeine are tracked by
    analysis passes, not encoded in the type.

    Workers are use-once values in the sense that after `worker.burnout`, the
    value is consumed and no further ops may use it (enforced by verifier).

    Assembly:
    ```
    !worker.human<senior>
    !worker.human<intern>   // handle with care
    ```
  }];

  let parameters = (ins "SkillLevel":$skill);
  let assemblyFormat = "`<` $skill `>`";

  let extraClassDeclaration = [{
    int64_t baseProductivity() const;
    double  bugIntroductionRate() const;
  }];
}

def Worker_CommitType : Worker_Type<"Commit", "commit"> {
  let summary = "A git commit. May or may not compile on the first try.";
  let description = [{
    Represents the output of `worker.code` or `worker.debug`. A commit is an
    opaque value representing a change to the codebase.

    Commits carry a `quality_hint` attribute set by the code generator based on
    the author's skill level and caffeine state. This hint is consumed by
    `worker.test` to determine pass/fail probability.

    The `quality_hint` is an integer in [0, 100]:
    - 0–30:  "this will definitely fail review"
    - 31–60: "needs some work"
    - 61–85: "probably fine"
    - 86–100: "staff engineer hour"
  }];
}

def Worker_BugType : Worker_Type<"Bug", "bug"> {
  let summary = "A bug. Tragically common. Feeds the Jira ecosystem.";
  let description = [{
    Produced by `worker.test` when tests fail, or implicitly by `worker.code` at
    high caffeine levels. The `severity` parameter indicates how bad the damage is.

    Bugs are the connective tissue between the `worker` and `jira` dialects:
    `jira.create_ticket` consumes a `worker.bug` to create a ticket.

    Bugs with severity `prod_down` are modeled with `HasRecursiveMemoryEffects`
    because they affect everyone.
  }];

  let parameters = (ins "BugSeverity":$severity);
  let assemblyFormat = "`<` $severity `>`";
}

def Worker_TestResultType : Worker_Type<"TestResult", "test_result"> {
  let summary = "Result of a test run. Rarely the answer you want.";
  let description = [{
    Produced by `worker.test`. The `passed` parameter encodes whether the tests
    passed. In practice, `worker.test_result<false>` is far more common at
    the beginning of a sprint and `worker.test_result<true>` is what you have
    after 3 rounds of `worker.debug`.

    Note: `worker.test_result<true>` does not mean "correct." It means "the
    tests passed." These are different things.
  }];

  let parameters = (ins "bool":$passed);
  let assemblyFormat = "`<` ( `pass` | `fail` ) `>`";

  // Custom assembly: "pass" for true, "fail" for false
  let hasCustomAssemblyFormat = 1;
}

def Worker_CaffeineType : Worker_Type<"Caffeine", "caffeine"> {
  let summary = "Caffeine. The lifeblood of engineering. Handle above 400mg with care.";
  let description = [{
    Represents a dose of caffeine in milligrams. Consumed by `worker.caffeinate`.

    Typical values:
    - Espresso:     63mg
    - Drip coffee: 150mg
    - Energy drink: 80mg
    - `--ffast-coffee` default: 200mg (two coffees worth)
    - "I have a deadline" mode: 600mg (chaos imminent)

    The `CaffeineToxicityAnalysis` forward dataflow analysis sums `caffeine<mg>`
    values consumed by each worker and warns/errors at thresholds.
  }];

  let parameters = (ins "int64_t":$mg);
  let assemblyFormat = "`<` $mg `mg` `>`";
}

// ── Operations ───────────────────────────────────────────────────────────────

def Worker_CodeOp : Worker_Op<"code"> {
  let summary = "Write code for a given task. Core value-producing op.";
  let description = [{
    The fundamental productive act. Takes a human and a task; produces a commit.
    The commit quality is influenced by the worker's skill level and (implicitly)
    their current caffeine level as tracked by analysis.

    If the worker's caffeine level is in the danger zone (400–800mg), the commit
    quality is boosted by 20% but bug introduction rate doubles. The optimizer
    can use this information — or ignore it and use `--ffast-coffee` anyway.

    Example:
    ```mlir
    %commit = worker.code(%alice, %task)
                : (!worker.human<senior>, !jira.ticket<blocker>) -> !worker.commit
    ```
  }];

  let arguments = (ins
    Worker_HumanType:$worker,
    AnyType:$task
  );
  let results = (outs Worker_CommitType:$commit);

  let assemblyFormat = [{
    `(` $worker `,` $task `)` attr-dict `:` `(` type($worker) `,` type($task) `)` `->` type($commit)
  }];
}

def Worker_TestOp : Worker_Op<"test"> {
  let summary = "Run tests against a commit. Results may surprise you.";
  let description = [{
    Executes the test suite against a commit. Returns a `test_result` indicating
    pass or fail. The probability of failure is a function of the author's skill
    level and the commit's quality hint.

    If the result is `test_result<false>`, downstream ops may produce a `bug`
    value via `worker.extract_bug`.

    Note: passing tests is a necessary but not sufficient condition for correct
    software. The compiler does not model this nuance.

    Example:
    ```mlir
    %result = worker.test(%commit) : (!worker.commit) -> !worker.test_result<pass>
    // %result may disappoint at runtime
    ```
  }];

  let arguments = (ins Worker_CommitType:$commit);
  let results  = (outs Worker_TestResultType:$result);

  let assemblyFormat = [{
    `(` $commit `)` attr-dict `:` `(` type($commit) `)` `->` type($result)
  }];
}

def Worker_ExtractBugOp : Worker_Op<"extract_bug", [Pure]> {
  let summary = "Extract a bug from a failed test result.";
  let description = [{
    Converts a `test_result<fail>` into a concrete `bug` value that can be
    passed to `jira.create_ticket` or `worker.debug`.

    The `severity` attribute models how bad the bug is. The verifier checks that
    the input `test_result` has `passed = false`; it is a compile-time error to
    extract a bug from a passing test.

    Example:
    ```mlir
    %bug = worker.extract_bug(%failed_result) {severity = #worker.severity<major>}
             : (!worker.test_result<fail>) -> !worker.bug<major>
    ```
  }];

  let arguments = (ins
    Worker_TestResultType:$failed_result,
    Worker_BugSeverityEnum:$severity
  );
  let results = (outs Worker_BugType:$bug);

  let assemblyFormat = [{
    `(` $failed_result `)` `{` `severity` `=` $severity `}`
    attr-dict `:` `(` type($failed_result) `)` `->` type($bug)
  }];

  let hasVerifier = 1;
}

def Worker_DebugOp : Worker_Op<"debug"> {
  let summary = "Fix a bug. May introduce 0–2 new bugs as a side effect.";
  let description = [{
    Attempts to fix a bug in a commit. Produces a new commit. The probability of
    introducing a new bug during debugging is:
      P(new_bug) = base_bug_rate(skill) * 0.5

    This is why the `DevCycleDetector` finds so many cycles.

    The `worker.debug` op is the entry point to the DevCycle™. It consumes a bug,
    produces a commit, which gets tested, which may produce more bugs, which get
    more tickets, which get assigned back to the same worker. Round and round.

    Example:
    ```mlir
    %fixed = worker.debug(%commit, %bug)
               : (!worker.commit, !worker.bug<major>) -> !worker.commit
    ```
  }];

  let arguments = (ins
    Worker_CommitType:$commit,
    Worker_BugType:$bug
  );
  let results = (outs Worker_CommitType:$fixed_commit);

  let assemblyFormat = [{
    `(` $commit `,` $bug `)` attr-dict `:` `(` type($commit) `,` type($bug) `)` `->` type($fixed_commit)
  }];
}

def Worker_CaffeinateOp : Worker_Op<"caffeinate"> {
  let summary = "Administer caffeine to a worker. See --ffast-coffee.";
  let description = [{
    Gives a worker a dose of caffeine, returning the (now more energized) worker.
    This is the op inserted by the `CoffeeSpeculativeBoostPass` when `--ffast-coffee`
    is enabled.

    The `CaffeineToxicityAnalysis` tracks cumulative caffeine per worker across
    the program. Once the running total exceeds:
    - 400mg: warning "worker entering danger zone (productivity↑, sanity↓)"
    - 800mg: error "CHAOS MODE: worker emits rant ops; bystanders affected"

    The `--ffast-coffee` pass cheerfully ignores these warnings by design.

    Example:
    ```mlir
    %coffee = worker.caffeine_dose(200 : i64)  // 200mg dose
    %wired  = worker.caffeinate(%alice, %coffee)
                : (!worker.human<senior>, !worker.caffeine<200mg>) -> !worker.human<senior>
    ```
  }];

  let arguments = (ins
    Worker_HumanType:$worker,
    Worker_CaffeineType:$dose
  );
  let results = (outs Worker_HumanType:$energized_worker);

  let assemblyFormat = [{
    `(` $worker `,` $dose `)` attr-dict
    `:` `(` type($worker) `,` type($dose) `)` `->` type($energized_worker)
  }];
}

def Worker_CaffeineDoseOp : Worker_Op<"caffeine_dose", [Pure]> {
  let summary = "Create a caffeine value of specified milligrams.";
  let description = [{
    Constant-like op that creates a caffeine dose. Used as input to
    `worker.caffeinate`. The `mg` must be positive.

    Canonical values:
    - 63mg  : single espresso
    - 150mg : drip coffee
    - 200mg : `--ffast-coffee` default
    - 400mg : "is that your third Red Bull?"
  }];

  let arguments = (ins I64Attr:$mg);
  let results  = (outs Worker_CaffeineType:$dose);

  let assemblyFormat = [{
    `(` $mg `)` attr-dict `:` type($dose)
  }];

  let hasFolder = 1;
  let hasVerifier = 1;
}

def Worker_SlackOp : Worker_Op<"slack", [Pure]> {
  let summary = "Browse Slack. Worker unchanged; time passes anyway.";
  let description = [{
    Models the act of reading Slack messages. The worker's SSA value is unchanged
    (they're still the same person), but `MeetingOverheadAnalysis` counts Slack
    time as non-productive.

    This op is `Pure` because it has no observable effects on the IR. The effects
    on the worker's soul are not modeled.

    The `EliminateRedundantMeetings` pass also DCE's chains of `worker.slack` ops
    (because it's fundamentally the same waste).

    Example:
    ```mlir
    %same_bob = worker.slack(%bob) {minutes = 47 : i64} : (!worker.human<junior>) -> !worker.human<junior>
    // %same_bob is %bob. Nothing was accomplished.
    ```
  }];

  let arguments = (ins
    Worker_HumanType:$worker,
    DefaultValuedAttr<I64Attr, "15">:$minutes
  );
  let results = (outs Worker_HumanType:$same_worker);

  let assemblyFormat = [{
    `(` $worker `)` attr-dict `:` `(` type($worker) `)` `->` type($same_worker)
  }];

  let hasFolder = 1;  // folds to the input worker (obviously)
}

def Worker_CodeReviewOp : Worker_Op<"code_review"> {
  let summary = "Perform a code review. Produces comments and, eventually, approval.";
  let description = [{
    A senior worker reviews a commit. Returns a reviewed commit (with inline
    comments encoded as attributes) and a `passed` flag.

    If `passed = false`, the commit goes back to the author for changes, which
    may trigger another `worker.code` → `worker.code_review` cycle. The
    `DevCycleDetector` tracks review cycles separately from bug cycles.

    Interesting property: reviewers with `staff` skill level produce the most
    nit-picks but also the most educational reviews.

    Example:
    ```mlir
    %reviewed, %approved = worker.code_review(%commit, %alice)
      {nit_threshold = 5 : i64}
      : (!worker.commit, !worker.human<staff>) -> (!worker.commit, i1)
    ```
  }];

  let arguments = (ins
    Worker_CommitType:$commit,
    Worker_HumanType:$reviewer,
    DefaultValuedAttr<I64Attr, "5">:$nit_threshold
  );
  let results = (outs
    Worker_CommitType:$reviewed_commit,
    I1:$approved
  );

  let assemblyFormat = [{
    `(` $commit `,` $reviewer `)` attr-dict
    `:` `(` type($commit) `,` type($reviewer) `)` `->` `(` type($reviewed_commit) `,` type($approved) `)`
  }];
}

def Worker_BurnoutOp : Worker_Op<"burnout", [
    // Burnout is terminal. No results. Worker value consumed.
    Terminator
]> {
  let summary = "Terminal op. Worker is done. Please provide vacation days.";
  let description = [{
    Represents worker burnout. This is a terminal operation: once a worker burns
    out, their `human` value cannot be used in any further op. The verifier checks
    that no uses of the burned-out worker value exist after this op.

    Burnout is triggered automatically by the `BurnoutPreventionPass` when it
    detects that a worker's cumulative morale drain exceeds the morale budget.
    Without the pass, engineers typically catch this at runtime (resignation letter).

    Example:
    ```mlir
    worker.burnout(%alice) {reason = "pivots, meetings, no vacation, --ffast-coffee"}
      : (!worker.human<senior>) -> ()
    ```
  }];

  let arguments = (ins
    Worker_HumanType:$worker,
    OptionalAttr<StrAttr>:$reason
  );

  let assemblyFormat = [{
    `(` $worker `)` attr-dict `:` `(` type($worker) `)` `->` `(` `)`
  }];
}

def Worker_VacationOp : Worker_Op<"vacation"> {
  let summary = "Restorative op. Recovers worker morale. Blocked by sprint regions.";
  let description = [{
    Gives the worker time off. Returns the same worker with restored morale.
    `days` must be >= 1. The verifier checks that this op does not appear inside
    a `manager.sprint` region (vacations during sprints are... not approved).

    This is the antidote to `worker.burnout`. The `BurnoutPreventionPass`
    inserts `worker.vacation` checkpoints at morale-restoration points determined
    by a liveness analysis of morale depletion.

    Example:
    ```mlir
    // Outside of any sprint region:
    %rested_alice = worker.vacation(%alice) {days = 10 : i64}
                      : (!worker.human<senior>) -> !worker.human<senior>
    ```
  }];

  let arguments = (ins
    Worker_HumanType:$worker,
    DefaultValuedAttr<I64Attr, "5">:$days
  );
  let results = (outs Worker_HumanType:$rested_worker);

  let assemblyFormat = [{
    `(` $worker `)` `{` `days` `=` $days `}` attr-dict
    `:` `(` type($worker) `)` `->` type($rested_worker)
  }];

  let hasVerifier = 1;  // checks: not inside manager.sprint
}

def Worker_RantOp : Worker_Op<"rant"> {
  let summary = "Uncontrolled rant. Emitted by over-caffeinated workers. Lowers team morale.";
  let description = [{
    Produced when a worker's caffeine level exceeds 800mg. Represents an
    unhinged message in Slack, an heated code review comment, or a 3am email
    to the mailing list about spaces vs tabs.

    `worker.rant` is a side-effectful op with no results. It lowers the morale of
    all other workers in scope (tracked by `CaffeineToxicityAnalysis` as a
    secondary effect model).

    The `--ffast-coffee` pass is aware it may produce rants and notes this in
    diagnostics: "☕ Note: rant ops may appear. This is a known limitation."

    This op is inserted automatically by the chaos model; users should not write
    it directly. If you find yourself writing `worker.rant` manually, please take
    a break.
  }];

  let arguments = (ins
    Worker_HumanType:$ranting_worker,
    StrAttr:$message,
    I64Attr:$affected_workers_count
  );

  let assemblyFormat = [{
    `(` $ranting_worker `)` `{` `msg` `=` $message `,` `blast_radius` `=` $affected_workers_count `}`
    attr-dict `:` `(` type($ranting_worker) `)` `->` `(` `)`
  }];
}

#endif // WORKER_DIALECT_TD
