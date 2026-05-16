// RUN: manager-opt %s --sprint-realism 2>&1 | FileCheck %s
// RUN: manager-opt %s --sprint-realism='realism-factor=3.0 verbose-realism=true' \
// RUN:   2>&1 | FileCheck %s --check-prefix=VERBOSE

// Tests the SprintRealismPass: story point estimates are halved and rounded to
// nearest Fibonacci. Roadmap promises get confidence annotations.

// CHECK: sprint-realism:

module {
  func.func @estimation_theater() {
    %budget = "manager.budget"() : () -> !manager.budget
    %alice = manager.hire(%budget) {role = #manager<role senior>}
               : (!manager.budget) -> !manager.employee<senior>

    // ── Story point estimates ──────────────────────────────────────────────

    // 13 pts / 2 = 6.5 → rounds to 8 (next Fibonacci above 7).
    // CHECK: 13 pts → 8 pts
    %t1 = jira.create_ticket {title = "Rewrite everything in Rust", priority = #jira<priority major>}
            : () -> !jira.ticket<major>
    %e1 = jira.estimate(%t1) {points = 13 : i64}
            : (!jira.ticket<major>) -> !jira.story_points<13pts>

    // 8 pts / 2 = 4 → rounds to 5 (next Fibonacci above 4).
    // CHECK: 8 pts → 5 pts
    %t2 = jira.create_ticket {title = "Add tests (haha)", priority = #jira<priority minor>}
            : () -> !jira.ticket<minor>
    %e2 = jira.estimate(%t2) {points = 8 : i64}
            : (!jira.ticket<minor>) -> !jira.story_points<8pts>

    // 3 pts / 2 = 1.5 → rounds to 2 (already Fibonacci).
    // CHECK: 3 pts → 2 pts
    %t3 = jira.create_ticket {title = "Fix typo in README", priority = #jira<priority trivial>}
            : () -> !jira.ticket<trivial>
    %e3 = jira.estimate(%t3) {points = 3 : i64}
            : (!jira.ticket<trivial>) -> !jira.story_points<3pts>

    // ── Overcommitted sprint ───────────────────────────────────────────────
    // 3 tickets, realistic avg 3pts each = 9pts estimated load.
    // Sprint capacity = 5. Warning expected.
    // CHECK: overcommitted
    %sprint = jira.sprint_start(%t1, %t2, %t3)
                {capacity = 5 : i64, number = 1 : i64, name = "Optimism Sprint"}
                : (!jira.ticket<major>, !jira.ticket<minor>, !jira.ticket<trivial>)
                -> !jira.sprint<cap: 5, #1>

    // ── Roadmap confidence decay ───────────────────────────────────────────
    %s0 = "manager.strategy"() {revision = 0 : i32} : () -> !manager.strategy<rev: 0>
    %s1 = manager.pivot(%s0) {to = #manager<strategy growth>}
            : (!manager.strategy<rev: 0>) -> !manager.strategy<rev: 1>

    // CHECK: Q1=70%, Q2=40%, Q3=20%, Q4=5%
    %roadmap = manager.roadmap(%s1) {num_quarters = 4 : i64}
                 : (!manager.strategy<rev: 1>) -> !manager.promise<due: 8, confidence: 15>

    // VERBOSE: sprint-realism: 13 pts → 8 pts (÷3.0, rounded to nearest Fibonacci)
    // VERBOSE: sprint-realism: 8 pts → 3 pts
    // VERBOSE: sprint-realism: 3 pts → 1 pts

    return
  }
}
