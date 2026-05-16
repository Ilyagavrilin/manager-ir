//===- JiraDialect.td - Jira Dialect Definition -------------*- tablegen -*-===//
//
// The Jira dialect: bureaucratic task tracking in IR form.
// Tickets open. Tickets close. Tickets reopen. This is the way.
//
//===----------------------------------------------------------------------===//

#ifndef JIRA_DIALECT_TD
#define JIRA_DIALECT_TD

include "mlir/IR/OpBase.td"
include "mlir/IR/AttrTypeBase.td"
include "mlir/IR/EnumAttr.td"
include "mlir/Interfaces/SideEffectInterfaces.td"

// ── Dialect ─────────────────────────────────────────────────────────────────

def Jira_Dialect : Dialect {
  let name = "jira";
  let cppNamespace = "::mlir::jira";
  let summary = "The Jira dialect: task tracking as a first-class IR citizen.";
  let description = [{
    The `jira` dialect models the full lifecycle of software tasks. It is the
    connective tissue between the `manager` dialect (which delegates work) and
    the `worker` dialect (which does work). Tragically, it is also the home of
    the DevCycle™.

    ### The DevCycle™

    The eternal cycle:
    ```
    worker.code → worker.test (fail) → worker.extract_bug
      → jira.create_ticket → jira.assign → worker.debug
      → worker.code (again) → ...
    ```

    The `DevCycleDetector` analysis finds these cycles using Tarjan's SCC
    algorithm over the operation dependency graph. Cycles of length ≤ 6 are
    warnings. Cycles of length > 6 are errors ("this team needs help").
    After 3 reopen cycles on the same ticket, the `zombie` attribute is set.

    ### Story Point Economics

    Story point estimates are fictional. The `SprintRealismPass` divides all
    `jira.estimate` values by 2 to account for:
    - Meetings (20%)
    - Unexpected incidents (15%)
    - Slack time (10%)
    - Context switching (5%)
    - General entropy (∞)

    ### Ticket Lifecycle

    ```
    create_ticket → assign → [code/debug cycle] → close_ticket
                                      ↑                    |
                                      └────── reopen_ticket ┘  (zombie territory)
    ```
  }];

  let useDefaultTypePrinterParser = 1;
  let useDefaultAttributePrinterParser = 0;
}

// ── Base classes ─────────────────────────────────────────────────────────────

class Jira_Op<string mnemonic, list<Trait> traits = []>
    : Op<Jira_Dialect, mnemonic, traits>;

class Jira_Type<string name, string typeMnemonic, list<Trait> traits = []>
    : TypeDef<Jira_Dialect, name, traits> {
  let mnemonic = typeMnemonic;
}

// ── Enums ────────────────────────────────────────────────────────────────────

def Jira_PriorityEnum : I32EnumAttr<"TicketPriority",
    "How urgent is this ticket, according to whoever filed it.", [
  I32EnumAttrCase<"NiceToHave",  0, "nice_to_have">,   // theoretical existence only
  I32EnumAttrCase<"Trivial",     1, "trivial">,
  I32EnumAttrCase<"Minor",       2, "minor">,
  I32EnumAttrCase<"Major",       3, "major">,
  I32EnumAttrCase<"Critical",    4, "critical">,
  I32EnumAttrCase<"Blocker",     5, "blocker">          // everything is a blocker
]> {
  let cppNamespace = "::mlir::jira";
  let genSpecializedAttr = 1;
}

def Jira_TicketStatusEnum : I32EnumAttr<"TicketStatus",
    "Current state of a ticket in its lifecycle.", [
  I32EnumAttrCase<"Open",        0, "open">,
  I32EnumAttrCase<"InProgress",  1, "in_progress">,
  I32EnumAttrCase<"InReview",    2, "in_review">,
  I32EnumAttrCase<"Closed",      3, "closed">,
  // The worst state:
  I32EnumAttrCase<"Zombie",      4, "zombie">   // closed then reopened 3+ times
]> {
  let cppNamespace = "::mlir::jira";
  let genSpecializedAttr = 1;
}

// ── Types ────────────────────────────────────────────────────────────────────

def Jira_TicketType : Jira_Type<"Ticket", "ticket"> {
  let summary = "A Jira ticket. Will be reopened at least once.";
  let description = [{
    Represents a single Jira ticket. Parametrized by priority, because not all
    tickets are created equal (though management will insist they are all blockers).

    The `reopen_count` is tracked by analysis, not encoded in the type — the type
    only carries the priority. Status transitions are modeled by the ops themselves.

    Special status: a ticket that has been reopened ≥3 times becomes a `zombie`
    ticket. Zombie tickets are never truly closed; they are only suppressed.

    Assembly:
    ```
    !jira.ticket<blocker>    // most common in production
    !jira.ticket<nice_to_have>  // never touched; grows cobwebs
    ```
  }];

  let parameters = (ins "TicketPriority":$priority);
  let assemblyFormat = "`<` $priority `>`";
}

def Jira_SprintType : Jira_Type<"Sprint", "sprint"> {
  let summary = "A sprint. Always overcommitted. Rarely fully delivered.";
  let description = [{
    Represents a Jira sprint — a time-boxed unit of work with a capacity (in
    story points) and a set of committed tickets. The fundamental invariant:

        committed_points > capacity_points

    Always. Without exception. The `SprintRealismPass` verifies this invariant
    (as a warning, not an error, because what are you going to do about it).

    Sprints are created by `jira.sprint_start` and completed by `jira.sprint_end`.
    The sprint end op reports `completed` and `carried_over` ticket sets;
    `carried_over` is never empty.
  }];

  let parameters = (ins
    "int64_t":$capacity,
    "int64_t":$sprint_number
  );
  let assemblyFormat = "`<` `cap` `:` $capacity `,` `sprint` $sprint_number `>`";
}

def Jira_StoryPointsType : Jira_Type<"StoryPoints", "story_points"> {
  let summary = "A story point estimate. Wrong, but at least consistently wrong.";
  let description = [{
    Represents an effort estimate in story points. Uses Fibonacci sequence values
    (1, 2, 3, 5, 8, 13, 21, 40, 100) because estimation is non-linear.

    The `SprintRealismPass` divides all story point values by 2, which is a better
    model of reality than whatever the team estimated.

    The verifier checks that the `points` value is a valid Fibonacci number.
    (Engineers who estimate in "2.5 points" will receive a compile error.)
  }];

  let parameters = (ins "int64_t":$points);
  let assemblyFormat = "`<` $points `pts` `>`";

  let extraClassDeclaration = [{
    static bool isFibonacci(int64_t n);
  }];
}

def Jira_ClosedTicketType : Jira_Type<"ClosedTicket", "closed_ticket"> {
  let summary = "A closed ticket. May not stay closed.";
  let description = [{
    Represents a ticket in the `closed` state. Produced by `jira.close_ticket`,
    consumed by `jira.reopen_ticket` (which converts it back to a `ticket`).

    Having a separate type for closed tickets allows the verifier to catch
    attempts to assign or work on closed tickets — a compile-time enforcement of
    the rule "don't reopen closed tickets... except when you do."
  }];

  let parameters = (ins "TicketPriority":$priority, "uint32_t":$reopen_count);
  let assemblyFormat = "`<` $priority `,` `reopen_count` `:` $reopen_count `>`";
}

// ── Operations ───────────────────────────────────────────────────────────────

def Jira_CreateTicketOp : Jira_Op<"create_ticket"> {
  let summary = "Create a new Jira ticket. The beginning of the cycle.";
  let description = [{
    Creates a new ticket. The `title` and `priority` are required; `description`
    is optional (and usually omitted, as is tradition).

    The `DevCycleDetector` counts the number of times the same logical feature
    area generates tickets as a proxy for cycle depth.

    Note: The verifier warns if `priority = blocker` because empirical data shows
    100% of tickets are filed as blocker regardless of actual severity.

    Example:
    ```mlir
    %t = jira.create_ticket {
           title    = "Login button is 1px off",
           priority = #jira.priority<blocker>,   // naturally
           description = "it's really bothering me"
         } : () -> !jira.ticket<blocker>
    ```
  }];

  let arguments = (ins
    StrAttr:$title,
    Jira_PriorityEnum:$priority,
    OptionalAttr<StrAttr>:$description,
    // Links to originating bug, if any
    OptionalAttr<UnitAttr>:$from_bug
  );
  let results = (outs Jira_TicketType:$ticket);

  let assemblyFormat = [{
    `{`
      `title` `=` $title `,`
      `priority` `=` $priority
      (`,` `description` `=` $description^)?
      (`,` `from_bug` $from_bug^)?
    `}`
    attr-dict `:` `(` `)` `->` type($ticket)
  }];

  let hasVerifier = 1;  // warns on blocker priority (sarcastically)
}

def Jira_AssignOp : Jira_Op<"assign"> {
  let summary = "Assign a ticket to an employee. Their morale -= 1.";
  let description = [{
    Assigns a ticket to a worker. Returns the ticket with assignment metadata.
    This op has a side effect on the assignee's morale (tracked by analysis),
    which is why it is not `Pure`.

    If the assignee is an `intern`, the verifier warns: "assigning blocker to
    intern: this will be educational." If the assignee already has >5 open
    tickets, the verifier warns: "this person is drowning."

    Example:
    ```mlir
    %assigned = jira.assign(%ticket, %bob)
                  : (!jira.ticket<major>, !worker.human<mid>) -> !jira.ticket<major>
    ```
  }];

  let arguments = (ins
    Jira_TicketType:$ticket,
    AnyType:$assignee  // worker.human<*>
  );
  let results = (outs Jira_TicketType:$assigned_ticket);

  let assemblyFormat = [{
    `(` $ticket `,` $assignee `)` attr-dict
    `:` `(` type($ticket) `,` type($assignee) `)` `->` type($assigned_ticket)
  }];

  let hasVerifier = 1;
}

def Jira_CloseTicketOp : Jira_Op<"close_ticket"> {
  let summary = "Close a ticket. Optimistically. It may reopen.";
  let description = [{
    Transitions a ticket to closed state. Produces a `closed_ticket` type.
    The `closing_comment` is optional; "Fixed." with no further context is
    the default in practice.

    After closing, if any `worker.test` in the dependency chain produced a
    `test_result<fail>` that was never resolved, the verifier will warn:
    "closing ticket with unresolved test failures: brave choice."

    Example:
    ```mlir
    %closed = jira.close_ticket(%ticket) {comment = "Fixed. Probably."}
                : (!jira.ticket<major>) -> !jira.closed_ticket<major, reopen_count: 0>
    ```
  }];

  let arguments = (ins
    Jira_TicketType:$ticket,
    OptionalAttr<StrAttr>:$closing_comment
  );
  let results = (outs Jira_ClosedTicketType:$closed_ticket);

  let assemblyFormat = [{
    `(` $ticket `)` attr-dict `:` `(` type($ticket) `)` `->` type($closed_ticket)
  }];
}

def Jira_ReopenTicketOp : Jira_Op<"reopen_ticket"> {
  let summary = "Reopen a closed ticket. Increments the reopen counter.";
  let description = [{
    The existential opposite of `jira.close_ticket`. Takes a `closed_ticket`,
    increments its `reopen_count`, and returns a live `ticket`.

    If `reopen_count` reaches 3, the ticket is promoted to zombie status:
    `!jira.ticket<priority>` but with a `zombie = true` attribute set by the
    verifier. Zombie tickets are tracked specially by `DevCycleDetector`.

    The verifier emits increasingly dramatic warnings:
    - reopen 1: "Oh no."
    - reopen 2: "Not again."
    - reopen 3: "This ticket is now a zombie. It cannot be killed."

    Example:
    ```mlir
    %reopened = jira.reopen_ticket(%closed) {reason = "staging works, prod doesn't"}
                  : (!jira.closed_ticket<major, reopen_count: 1>) -> !jira.ticket<major>
    ```
  }];

  let arguments = (ins
    Jira_ClosedTicketType:$closed_ticket,
    StrAttr:$reason
  );
  let results = (outs Jira_TicketType:$reopened_ticket);

  let assemblyFormat = [{
    `(` $closed_ticket `)` `{` `reason` `=` $reason `}` attr-dict
    `:` `(` type($closed_ticket) `)` `->` type($reopened_ticket)
  }];

  let hasVerifier = 1;
}

def Jira_EstimateOp : Jira_Op<"estimate", [Pure]> {
  let summary = "Estimate effort in story points. Will be wrong.";
  let description = [{
    Produces a story point estimate for a ticket. The estimate is a Fibonacci
    number chosen during planning poker — a process that gives the illusion of
    precision while being fundamentally guesswork.

    The `SprintRealismPass` divides the `points` attribute by 2 (and rounds up to
    the next Fibonacci number) to produce a "realistic" estimate. The pass emits:
    "sprint-realism: your estimate was X, reality is Y. You're welcome."

    `jira.estimate` is `Pure` because the act of estimating has no side effects.
    The consequences of wrong estimates are not modeled (they are too numerous).

    Example:
    ```mlir
    %est = jira.estimate(%ticket) {points = 8 : i64}
             : (!jira.ticket<major>) -> !jira.story_points<8pts>
    // After --sprint-realism: points become 5
    ```
  }];

  let arguments = (ins
    Jira_TicketType:$ticket,
    I64Attr:$points  // must be Fibonacci; verifier checks
  );
  let results = (outs Jira_StoryPointsType:$estimate);

  let assemblyFormat = [{
    `(` $ticket `)` `{` `points` `=` $points `}` attr-dict
    `:` `(` type($ticket) `)` `->` type($estimate)
  }];

  let hasVerifier = 1;  // checks Fibonacci constraint
  let hasFolder = 1;    // constant-folds if ticket type is fully known
}

def Jira_BlameOp : Jira_Op<"blame", [Pure]> {
  let summary = "Find who introduced a bug. Uses git blame semantics.";
  let description = [{
    Given a commit and a bug, determines the employee responsible. This is used
    by management before `manager.quarterly_review` — the results are equally
    unrelated to actual performance.

    The op is `Pure` because finding blame has no side effects on the code.
    The side effects on team culture are not modeled.

    The `DevCycleDetector` tracks blame assignments per employee and warns when
    the same engineer is blamed in every cycle: "consider: the process is broken,
    not the person."

    Example:
    ```mlir
    %culprit = jira.blame(%commit, %bug)
                 : (!worker.commit, !worker.bug<major>) -> !manager.employee<junior>
    // culprit is whoever wrote the code, not whoever approved it
    ```
  }];

  let arguments = (ins
    AnyType:$commit,  // worker.commit
    AnyType:$bug      // worker.bug<*>
  );
  let results = (outs AnyType:$responsible);  // manager.employee<*>

  let assemblyFormat = [{
    `(` $commit `,` $bug `)` attr-dict
    `:` `(` type($commit) `,` type($bug) `)` `->` type($responsible)
  }];
}

def Jira_SprintStartOp : Jira_Op<"sprint_start"> {
  let summary = "Begin a sprint. Commits the team to more than is possible.";
  let description = [{
    Creates a sprint from a set of tickets and a capacity. The verifier checks
    the story point sum against capacity and emits a warning if overcommitted
    (which is always; the warning is always emitted).

    The sprint value is consumed by `jira.sprint_end` and also feeds into
    `manager.sprint` regions.

    Example:
    ```mlir
    %sprint = jira.sprint_start(%t1, %t2, %t3) {capacity = 20 : i64, sprint_name = "Sprint 42"}
                : (!jira.ticket<major>, !jira.ticket<minor>, !jira.ticket<blocker>)
                -> !jira.sprint<cap: 20, #42>
    // story points: 8 + 5 + 13 = 26 (committed) > 20 (capacity)
    // warning: sprint is overcommitted by 30%. This is fine. (It is not fine.)
    ```
  }];

  let arguments = (ins
    Variadic<Jira_TicketType>:$tickets,
    I64Attr:$capacity,
    OptionalAttr<StrAttr>:$sprint_name,
    I64Attr:$sprint_number
  );
  let results = (outs Jira_SprintType:$sprint);

  let assemblyFormat = [{
    `(` $tickets `)` `{`
      `capacity` `=` $capacity
      (`,` `name` `=` $sprint_name^)?
      `,` `number` `=` $sprint_number
    `}`
    attr-dict `:` `(` type($tickets) `)` `->` type($sprint)
  }];

  let hasVerifier = 1;
}

def Jira_SprintOvercommitOp : Jira_Op<"sprint_overcommit"> {
  let summary = "Add one more ticket to an already-full sprint. Classic.";
  let description = [{
    The inevitable "can we just squeeze this in?" operation. Adds a ticket to a
    sprint that is already at or over capacity.

    The verifier emits warnings proportional to the overcommitment:
    - 1st call: "warning: sprint is now overcommitted."
    - 2nd call: "warning: seriously?"
    - 3rd call: "error: the sprint cannot physically contain more work."

    The 3rd warning is technically an error, but it is printed as a warning
    anyway because management will override it.

    Example:
    ```mlir
    %doomed = jira.sprint_overcommit(%sprint, %urgent_ticket) {justification = "it's quick"}
                : (!jira.sprint<cap: 20, #42>, !jira.ticket<critical>)
                -> !jira.sprint<cap: 20, #42>
    ```
  }];

  let arguments = (ins
    Jira_SprintType:$sprint,
    Jira_TicketType:$ticket,
    OptionalAttr<StrAttr>:$justification  // usually "it's quick" or "just this once"
  );
  let results = (outs Jira_SprintType:$overcommitted_sprint);

  let assemblyFormat = [{
    `(` $sprint `,` $ticket `)` attr-dict
    `:` `(` type($sprint) `,` type($ticket) `)` `->` type($overcommitted_sprint)
  }];

  let hasVerifier = 1;
}

def Jira_SprintEndOp : Jira_Op<"sprint_end", [AttrSizedResultSegments]> {
  let summary = "End the sprint. Separate delivered from carried-over work.";
  let description = [{
    Closes a sprint and partitions tickets into `completed` (done!) and
    `carried_over` (the eternal backlog grows). The verifier checks that
    `carried_over` is non-empty because it always is.

    The sprint retrospective (`retro_note` attribute) is optional and its
    contents are not analyzed. This accurately models reality.

    Example:
    ```mlir
    %done:1, %todo:2 = jira.sprint_end(%sprint) {
                         completed   = [%t1],
                         carried_over= [%t2, %t3],
                         retro_note  = "next time we'll plan better"  // haha
                       } : (!jira.sprint<cap: 20, #42>)
                         -> (!jira.closed_ticket<major, reopen_count: 0>,
                             !jira.ticket<minor>, !jira.ticket<blocker>)
    ```
  }];

  let arguments = (ins
    Jira_SprintType:$sprint,
    OptionalAttr<StrAttr>:$retro_note
  );
  let results = (outs
    Variadic<Jira_ClosedTicketType>:$completed,
    Variadic<Jira_TicketType>:$carried_over
  );

  let assemblyFormat = [{
    `(` $sprint `)` attr-dict `:` `(` type($sprint) `)` `->`
    `(` `completed` `:` type($completed) `,` `carried` `:` type($carried_over) `)`
  }];

  let hasVerifier = 1;  // checks carried_over non-empty
}

#endif // JIRA_DIALECT_TD
