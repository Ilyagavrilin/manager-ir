// RUN: manager-opt %s --caffeine-toxicity 2>&1 | FileCheck %s
// RUN: manager-opt %s --ffast-coffee --caffeine-toxicity 2>&1 | FileCheck %s --check-prefix=FAST

// Tests the caffeine toxicity analysis with manual caffeination and then
// with the --ffast-coffee speculative boost.

// CHECK-LABEL: caffeine-toxicity summary

module {
  func.func @manual_caffeination() {
    // A senior engineer starts their day.
    %budget = "manager.budget"() : () -> !manager.budget
    %alice = manager.hire(%budget) {role = #manager<role senior>, name = "Alice"}
               : (!manager.budget) -> !manager.employee<senior>

    // One espresso — safe zone (63mg).
    // CHECK-NOT: DANGER ZONE
    %dose1 = worker.caffeine_dose(63 : i64) : !worker.caffeine<63mg>
    %alice1 = worker.caffeinate(%alice, %dose1)
                : (!manager.employee<senior>, !worker.caffeine<63mg>)
                -> !worker.human<senior>
    %task1 = jira.create_ticket {title = "Implement OAuth2", priority = #jira<priority major>}
               : () -> !jira.ticket<major>
    %c1 = worker.code(%alice1, %task1)
            : (!worker.human<senior>, !jira.ticket<major>) -> !worker.commit

    // Second coffee — still safe (63 + 150 = 213mg).
    %dose2 = worker.caffeine_dose(150 : i64) : !worker.caffeine<150mg>
    %alice2 = worker.caffeinate(%alice1, %dose2)
                : (!worker.human<senior>, !worker.caffeine<150mg>)
                -> !worker.human<senior>

    // Third coffee pushes into danger zone (213 + 200 = 413mg).
    // CHECK: DANGER ZONE
    // CHECK: 413mg
    %dose3 = worker.caffeine_dose(200 : i64) : !worker.caffeine<200mg>
    %alice3 = worker.caffeinate(%alice2, %dose3)
                : (!worker.human<senior>, !worker.caffeine<200mg>)
                -> !worker.human<senior>
    %task2 = jira.create_ticket {title = "Fix the OAuth2 I just broke", priority = #jira<priority critical>}
               : () -> !jira.ticket<critical>
    %c2 = worker.code(%alice3, %task2)
            : (!worker.human<senior>, !jira.ticket<critical>) -> !worker.commit

    // Fourth dose — CHAOS (413 + 400 = 813mg).
    // CHECK: CHAOS MODE
    // CHECK: 813mg
    // CHECK: worker.rant
    %dose4 = worker.caffeine_dose(400 : i64) : !worker.caffeine<400mg>
    %alice4 = worker.caffeinate(%alice3, %dose4)
                : (!worker.human<senior>, !worker.caffeine<400mg>)
                -> !worker.human<senior>

    // The vacation resets caffeine (10 days * 100mg/day = 1000mg metabolized).
    // CHECK: vacation metabolized
    // CHECK: 0mg
    // CHECK: safe
    %alice5 = worker.vacation(%alice4) {days = 10 : i64}
                : (!worker.human<senior>) -> !worker.human<senior>

    return
  }

  // FAST: ☕ --ffast-coffee enabled
  // FAST: ffast-coffee: injected 200mg before worker.code
  func.func @fast_coffee_demo() {
    %budget = "manager.budget"() : () -> !manager.budget
    %bob = manager.hire(%budget) {role = #manager<role junior>, name = "Bob"}
             : (!manager.budget) -> !manager.employee<junior>
    %task = jira.create_ticket {title = "Add dark mode", priority = #jira<priority blocker>}
              : () -> !jira.ticket<blocker>

    // With --ffast-coffee, a caffeinate is inserted before this worker.code.
    // FAST: ☕ --ffast-coffee: injected 200mg
    %commit = worker.code(%bob, %task)
                : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit

    return
  }
}
