//===- ManagerDialect.td - Manager Dialect Definition -------*- tablegen -*-===//
//
// The Manager dialect: representing high-level corporate orchestration in IR.
// Managers delegate, synergize, and pivot. The optimizer mostly removes them.
//
//===----------------------------------------------------------------------===//

#ifndef MANAGER_DIALECT_TD
#define MANAGER_DIALECT_TD

include "mlir/IR/OpBase.td"
include "mlir/IR/AttrTypeBase.td"
include "mlir/IR/BuiltinAttributeInterfaces.td"
include "mlir/IR/EnumAttr.td"
include "mlir/Interfaces/SideEffectInterfaces.td"
include "mlir/Interfaces/CallInterfaces.td"
include "mlir/IR/SymbolInterfaces.td"

// ── Dialect ─────────────────────────────────────────────────────────────────

def Manager_Dialect : Dialect {
  let name = "manager";
  let cppNamespace = "::mlir::manager";
  let summary = "The Manager dialect: orchestrating humans at IR level.";
  let description = [{
    The `manager` dialect models high-level management operations. It sits at the
    top of the dialect lowering hierarchy, which means it will be the first thing
    the optimizer removes.

    Key design decisions:
    - `manager.synergize` folds to identity (synergy is not real)
    - `manager.meeting` with >5 attendees has no effects (they all zone out)
    - `manager.pivot` is a full memory fence: invalidates all downstream promises
    - `manager.sprint` uses a region to scope work; `IsolatedFromAbove` because
      management doesn't understand what engineering is actually doing

    This dialect is intended to be lowered to `worker` + `jira` dialects via the
    `--manager-lower` pass, which replaces every management op with 3x the worker
    ops and twice the Jira tickets.
  }];

  let useDefaultTypePrinterParser = 1;
  let useDefaultAttributePrinterParser = 0;
}

// ── Base classes ─────────────────────────────────────────────────────────────

class Manager_Op<string mnemonic, list<Trait> traits = []>
    : Op<Manager_Dialect, mnemonic, traits>;

class Manager_Type<string name, string typeMnemonic, list<Trait> traits = []>
    : TypeDef<Manager_Dialect, name, traits> {
  let mnemonic = typeMnemonic;
}

class Manager_Attr<string name, string attrMnemonic, list<Trait> traits = []>
    : AttrDef<Manager_Dialect, name, traits> {
  let mnemonic = attrMnemonic;
}

// ── Enums ────────────────────────────────────────────────────────────────────

def Manager_RoleEnum : I32EnumAttr<"EmployeeRole",
    "The role of an employee in the organizational hierarchy.", [
  I32EnumAttrCase<"Intern",          0, "intern">,
  I32EnumAttrCase<"Junior",          1, "junior">,
  I32EnumAttrCase<"Mid",             2, "mid">,
  I32EnumAttrCase<"Senior",          3, "senior">,
  I32EnumAttrCase<"Staff",           4, "staff">,
  I32EnumAttrCase<"Principal",       5, "principal">,
  I32EnumAttrCase<"Distinguished",   6, "distinguished">,
  // "Fellow" exists only in theory and LinkedIn profiles
  I32EnumAttrCase<"Fellow",          7, "fellow">
]> {
  let cppNamespace = "::mlir::manager";
  let genSpecializedAttr = 1;
}

def Manager_StrategyEnum : I32EnumAttr<"CompanyStrategy",
    "Current company strategy. Expected lifespan: one quarter.", [
  I32EnumAttrCase<"GrowthAtAllCosts",  0, "growth">,
  I32EnumAttrCase<"Profitability",     1, "profitability">,
  I32EnumAttrCase<"AIFirst",          2, "ai_first">,
  I32EnumAttrCase<"PlatformPlay",     3, "platform">,
  // Reserved for next pivot
  I32EnumAttrCase<"Unknown",          4, "unknown">
]> {
  let cppNamespace = "::mlir::manager";
  let genSpecializedAttr = 1;
}

// ── Types ────────────────────────────────────────────────────────────────────

def Manager_EmployeeType : Manager_Type<"Employee", "employee"> {
  let summary = "An employee. May or may not be productive.";
  let description = [{
    Represents a single employee in the organization. Parametrized by their role
    in the hierarchy. The `role` parameter affects base productivity scores
    visible to analysis passes.

    Note: `manager.employee<fellow>` is valid IR but has never been observed at
    runtime in the wild.

    Assembly format:
    ```
    manager.employee<senior>
    manager.employee<intern>   // most common at post-Series-B startups
    ```
  }];

  let parameters = (ins
    "EmployeeRole":$role
  );

  let assemblyFormat = "`<` $role `>`";

  let extraClassDeclaration = [{
    /// Base productivity score for this role (0–100).
    int64_t getBaseProductivity() const;

    /// Salary multiplier relative to junior. Used by budget analysis.
    double getSalaryMultiplier() const;
  }];
}

def Manager_BudgetType : Manager_Type<"Budget", "budget"> {
  let summary = "Corporate budget. Always less than requested.";
  let description = [{
    Represents a pool of money. Consumed by `manager.hire`. Budget values are
    always allocated conservatively by finance, which is why they are always
    insufficient.

    Budget is an opaque scalar; its actual value is deliberately hidden from
    engineering (they would just ask for more servers).
  }];
}

def Manager_StrategyType : Manager_Type<"Strategy", "strategy"> {
  let summary = "Current company strategy. Handle with care; may pivot.";
  let description = [{
    A strategy value. Consumed and produced by `manager.pivot`. All in-flight
    `manager.promise` values derived from a given strategy become undefined
    after a pivot — this is checked by the verifier.

    Strategies have a `revision` counter that increments on each pivot. After
    revision 3, employees stop paying attention.
  }];

  let parameters = (ins "uint32_t":$revision);
  let assemblyFormat = "`<` `rev` `:` $revision `>`";
}

def Manager_PromiseType : Manager_Type<"Promise", "promise"> {
  let summary = "A delegated promise. Will definitely be delivered.";
  let description = [{
    Returned by `manager.delegate`. Represents a commitment to deliver something.
    Promises have a due date (in sprint counts) and a confidence level (0–100).

    The `DevCycleDetector` analysis tracks promises that never resolve to actual
    deliverables.

    "A promise is just a `maybe` with a deadline." — Unknown engineer, 2019
  }];

  let parameters = (ins
    "uint32_t":$sprintsDue,
    "uint32_t":$confidence
  );
  let assemblyFormat = "`<` `due` `:` $sprintsDue `,` `confidence` `:` $confidence `>`";
}

def Manager_DeliverableType : Manager_Type<"Deliverable", "deliverable"> {
  let summary = "Something that was actually delivered. Rare.";
  let description = [{
    A concrete deliverable. Produced by `manager.sprint` when work is actually
    completed. The rarity of this type in practice is reflected in the fact that
    the `SprintRealismPass` halves the expected count.
  }];
}

// ── Operations ───────────────────────────────────────────────────────────────

def Manager_BudgetOp : Manager_Op<"budget", [Pure]> {
  let summary = "Create an infinite corporate budget. Assumed to be always available.";
  let results = (outs Manager_BudgetType:$result);
  let assemblyFormat = "attr-dict `:` type($result)";
}

def Manager_HireOp : Manager_Op<"hire", [
    // Hiring is side-effectful (touches headcount) but not memory-reading
]> {
  let summary = "Allocate a new employee from the headcount budget.";
  let description = [{
    Creates a new employee value. Consumes budget. May fail if headcount freeze
    is in effect (modeled as a verifier error when `budget` is exhausted).

    The `role` attribute determines the employee's starting skill tier. Note that
    actual skill level is a runtime property, invisible to the IR.

    Example:
    ```mlir
    %e = manager.hire(%budget) {role = #manager.role<senior>}
           : (!manager.budget) -> !manager.employee<senior>
    ```
  }];

  let arguments = (ins
    Manager_BudgetType:$budget,
    Manager_RoleEnum:$role,
    OptionalAttr<StrAttr>:$name  // for debugging; not semantically meaningful
  );
  let results = (outs Manager_EmployeeType:$employee);

  let assemblyFormat = [{
    `(` $budget `)` `{` `role` `=` $role (`name` `=` $name^)? `}`
    attr-dict `:` `(` type($budget) `)` `->` type($employee)
  }];

  let hasVerifier = 1;
}

def Manager_DelegateOp : Manager_Op<"delegate"> {
  let summary = "Delegate a task to a worker. Returns a promise.";
  let description = [{
    Assigns a task to an employee and returns a promise of completion. The
    `manager.delegate` op is intentionally non-blocking: the manager moves on
    immediately after delegation, confident that things will get done.

    The returned promise has a `confidence` of 70 by default. After 3 pivots on
    the same task, confidence is automatically degraded to 30 by analysis.

    Example:
    ```mlir
    %p = manager.delegate(%alice, %ticket)
           : (!manager.employee<senior>, !jira.ticket<blocker>) -> !manager.promise<due: 2, confidence: 70>
    ```
  }];

  let arguments = (ins
    Manager_EmployeeType:$employee,
    AnyType:$task  // accepts jira.ticket or any task-like type
  );
  let results = (outs Manager_PromiseType:$promise);

  let assemblyFormat = [{
    `(` $employee `,` $task `)` attr-dict `:` `(` type($employee) `,` type($task) `)` `->` type($promise)
  }];
}

def Manager_MeetingOp : Manager_Op<"meeting", [
    // Note: no Pure trait — meetings have the side effect of wasting time.
    // However EliminateRedundantMeetings removes them when attendee_count > 5
    // because at that point the side effects are indistinguishable from noise.
]> {
  let summary = "Schedule and execute a meeting. Consumes time, produces nothing.";
  let description = [{
    Models a synchronous meeting. All listed employees are blocked for
    `duration_minutes` (default 60). No results are produced.

    The `MeetingOverheadAnalysis` pass aggregates all meeting ops to compute the
    percentage of engineering time consumed by meetings. Values above 40% trigger
    a warning; values above 70% trigger an error labeled "you don't have an
    engineering team, you have a meeting club."

    The `EliminateRedundantMeetings` pass removes meetings with >5 attendees
    (empirical research shows that decisions in groups >5 are made by whoever
    speaks loudest, which is not modeled here).

    Example:
    ```mlir
    manager.meeting(%alice, %bob, %cto) {duration_minutes = 60 : i64, agenda = "synergy"}
      : (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<fellow>) -> ()
    ```
  }];

  let arguments = (ins
    Variadic<Manager_EmployeeType>:$attendees,
    DefaultValuedAttr<I64Attr, "60">:$duration_minutes,
    OptionalAttr<StrAttr>:$agenda  // rarely consulted
  );
  // Intentionally no results.

  let assemblyFormat = [{
    `(` $attendees `)` attr-dict `:` `(` type($attendees) `)` `->` `(` `)`
  }];

  let hasVerifier = 1;  // warns if agenda is null (often is)
}

def Manager_SynergizeOp : Manager_Op<"synergize", [Pure]> {
  let summary = "Apply synergy to a group of employees. Folds to identity.";
  let description = [{
    Takes a variadic list of employees, applies synergy, and returns them
    unchanged. This is the canonical example of a no-op in Manager-MLIR.

    The `SynergyFoldingPass` replaces all uses of synergized values with
    the original inputs, because synergy is not real.

    The op is `Pure` because it has no effects whatsoever. This is accurate.

    Example:
    ```mlir
    // What the IR says:
    %synergized:2 = manager.synergize(%alice, %bob)
                      : (!manager.employee<senior>, !manager.employee<mid>)
                      -> (!manager.employee<senior>, !manager.employee<mid>)

    // What the optimizer produces after --synergy-fold:
    // (nothing; %alice and %bob are used directly)
    ```
  }];

  let arguments = (ins Variadic<Manager_EmployeeType>:$employees);
  let results  = (outs Variadic<Manager_EmployeeType>:$synergized);

  let assemblyFormat = [{
    `(` $employees `)` attr-dict `:` `(` type($employees) `)` `->` `(` type($synergized) `)`
  }];

  // fold() returns the inputs directly — the optimizer will eliminate this op.
  let hasFolder = 1;
}

def Manager_PivotOp : Manager_Op<"pivot"> {
  let summary = "Pivot the company strategy. Invalidates all downstream promises.";
  let description = [{
    Changes the current strategy to a new one. This is a full "compiler fence"
    in Manager-MLIR: all in-flight `manager.promise` values created under the
    old strategy become undefined behavior.

    The verifier checks for uses of pre-pivot promises after the pivot point and
    reports them as errors with the message:
    "Promise used after pivot — this is why we can't have nice things."

    Pivots increment the strategy revision counter. After revision 3, the
    `DevCycleDetector` begins tracking pivot frequency as a signal of
    organizational chaos.

    Example:
    ```mlir
    %new_strategy = manager.pivot(%old_strategy) {new_strategy = #manager.strategy<ai_first>}
                      : (!manager.strategy<rev: 1>) -> !manager.strategy<rev: 2>
    ```
  }];

  let arguments = (ins
    Manager_StrategyType:$old_strategy,
    Manager_StrategyEnum:$new_strategy
  );
  let results = (outs Manager_StrategyType:$updated_strategy);

  let assemblyFormat = [{
    `(` $old_strategy `)` `{` `to` `=` $new_strategy `}`
    attr-dict `:` `(` type($old_strategy) `)` `->` type($updated_strategy)
  }];

  let hasVerifier = 1;
}

def Manager_QuarterlyReviewOp : Manager_Op<"quarterly_review", [Pure]> {
  let summary = "Evaluate employee performance. Result unrelated to actual work.";
  let description = [{
    Produces a performance rating in the range [1, 5]. The rating is determined
    by manager vibes, not by any measurable output. This is modeled as a
    non-deterministic op in the abstract semantics, but for compilation purposes
    it is treated as `Pure` (no side effects; can be CSE'd and DCE'd).

    Ironically, this op is `Pure` because the result doesn't matter.

    The `DevCycleDetector` tracks the correlation between quarterly review scores
    and DevCycle count. Empirical result: no correlation. Shocking.

    Example:
    ```mlir
    %rating = manager.quarterly_review(%alice) : (!manager.employee<senior>) -> i64
    // %rating is in [1, 5]; no promises about accuracy
    ```
  }];

  let arguments = (ins Manager_EmployeeType:$employee);
  let results  = (outs I64:$rating);

  let assemblyFormat = [{
    `(` $employee `)` attr-dict `:` `(` type($employee) `)` `->` type($rating)
  }];
}

def Manager_SprintOp : Manager_Op<"sprint", [
    IsolatedFromAbove,  // management has no idea what's happening inside
    RecursiveMemoryEffects,
    SingleBlockImplicitTerminator<"SprintEndOp">
]> {
  let summary = "A sprint: a time-boxed container of worker operations.";
  let description = [{
    Region-based op that models a sprint. The body region contains `worker` and
    `jira` ops representing the actual work done. The sprint is `IsolatedFromAbove`
    because management, despite sponsoring the sprint, cannot observe its internals.

    The sprint takes a capacity in story points (the planned work) and produces
    a list of deliverables (the actual work). The ratio is tracked by
    `SprintRealismPass` which notes that delivered / planned is always < 1.

    Sprints contain an implicit `manager.sprint_end` terminator that carries the
    delivered items out.

    Example:
    ```mlir
    %delivered:2 = manager.sprint(%sprint_def) {capacity = 20 : i64} {
      // worker and jira ops live here
      %t1 = jira.create_ticket {title = "Add feature X", priority = "major"} : () -> !jira.ticket<major>
      %c1 = worker.code(%bob, %t1) : (!worker.human<mid>, !jira.ticket<major>) -> !worker.commit
      manager.sprint_end [%c1] : [!worker.commit]
    } : () -> (!manager.deliverable, !manager.deliverable)
    ```
  }];

  let arguments = (ins
    DefaultValuedAttr<I64Attr, "10">:$capacity_points,
    DefaultValuedAttr<I64Attr, "14">:$duration_days,
    OptionalAttr<StrAttr>:$sprint_name
  );
  let results = (outs Variadic<Manager_DeliverableType>:$delivered);
  let regions  = (region SizedRegion<1>:$body);

  let assemblyFormat = [{
    (`name` `=` $sprint_name^)? attr-dict
    `capacity` `=` $capacity_points `pts` `,`
    `duration` `=` $duration_days `days`
    `->` `(` type($delivered) `)`
    $body
  }];

  let hasVerifier = 1;
}

def Manager_SprintEndOp : Manager_Op<"sprint_end", [
    Terminator,
    ParentOneOf<["SprintOp"]>
]> {
  let summary = "Terminator for manager.sprint. Carries delivered work out.";
  let description = [{
    Terminates a `manager.sprint` region. Lists the items that were actually
    completed during the sprint. The `SprintRealismPass` checks that the total
    story points of completed items <= 80% of sprint capacity (realistic baseline).
  }];

  let arguments = (ins Variadic<AnyType>:$completed);

  let assemblyFormat = [{
    `[` $completed `]` attr-dict `:` `[` type($completed) `]`
  }];

  // Zero-arg build needed by SingleBlockImplicitTerminator.
  let builders = [OpBuilder<(ins), [{
    build($_builder, $_state, /*completed=*/::mlir::ValueRange{});
  }]>];
}

def Manager_RoadmapOp : Manager_Op<"roadmap", [Pure]> {
  let summary = "Produce a multi-quarter roadmap. Accuracy degrades with time horizon.";
  let description = [{
    Generates a list of promised deliverables across `num_quarters` quarters.
    The first quarter has ~70% accuracy (confidence), the second ~40%, and
    beyond that the values are essentially aspirational fiction.

    The `SprintRealismPass` annotates each `roadmap` result with an effective
    confidence score based on its quarter index.

    Example:
    ```mlir
    %roadmap = manager.roadmap(%strategy) {num_quarters = 4 : i64}
                 : (!manager.strategy<rev: 2>) -> !manager.promise<due: 8, confidence: 15>
    ```
  }];

  let arguments = (ins
    Manager_StrategyType:$strategy,
    DefaultValuedAttr<I64Attr, "4">:$num_quarters
  );
  let results = (outs Manager_PromiseType:$roadmap);

  let assemblyFormat = [{
    `(` $strategy `)` attr-dict `:` `(` type($strategy) `)` `->` type($roadmap)
  }];
}

#endif // MANAGER_DIALECT_TD
