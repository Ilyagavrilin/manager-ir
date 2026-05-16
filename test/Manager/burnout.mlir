// RUN: manager-opt %s --burnout-prevention 2>&1 | FileCheck %s
// RUN: manager-opt %s --burnout-prevention --ffast-coffee --burnout-prevention \
// RUN:   2>&1 | FileCheck %s --check-prefix=DOUBLE
//
// Tests BurnoutPreventionPass: excessive coding/debugging/meetings should
// trigger vacation insertion. With --ffast-coffee the extra caffeine causes
// more bugs (not modeled at IR level, but the second --burnout-prevention
// run catches that morale went down faster).

// CHECK: burnout-prevention: inserted worker.vacation

module {
  func.func @overworked_engineer() {
    %budget = "manager.budget"() : () -> !manager.budget
    %alice = manager.hire(%budget) {role = #manager<role senior>, name = "Alice"}
               : (!manager.budget) -> !manager.employee<senior>

    // Alice codes for a long time without rest. Each worker.code costs -2 morale.
    // Starting at 100, after enough ops she'll drop below threshold (20).
    // 100 - (35 ops * avg ~2.3 drain) = below 20 somewhere around op 35.

    %t1 = jira.create_ticket {title = "Feature A", priority = #jira<priority major>} : () -> !jira.ticket<major>
    %t2 = jira.create_ticket {title = "Feature B", priority = #jira<priority major>} : () -> !jira.ticket<major>
    %t3 = jira.create_ticket {title = "Feature C", priority = #jira<priority minor>} : () -> !jira.ticket<minor>
    %t4 = jira.create_ticket {title = "Bug: A broke B", priority = #jira<priority critical>} : () -> !jira.ticket<critical>

    %c1 = worker.code(%alice, %t1) : (!manager.employee<senior>, !jira.ticket<major>) -> !worker.commit
    %c2 = worker.code(%alice, %t2) : (!manager.employee<senior>, !jira.ticket<major>) -> !worker.commit
    // Meetings drain -3 each.
    manager.meeting(%alice) {duration_minutes = 60 : i64, agenda = "standup"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%alice) {duration_minutes = 60 : i64}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%alice) {duration_minutes = 60 : i64}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%alice) {duration_minutes = 90 : i64, agenda = "planning"}
      : (!manager.employee<senior>) -> ()

    // More coding.
    %r1 = worker.test(%c1) : (!worker.commit) -> !worker.test_result<fail>
    %b1 = worker.extract_bug(%r1) {severity = #worker<severity major>}
            : (!worker.test_result<fail>) -> !worker.bug<major>
    %c3 = worker.debug(%c1, %b1) : (!worker.commit, !worker.bug<major>) -> !worker.commit
    %r2 = worker.test(%c3) : (!worker.commit) -> !worker.test_result<fail>
    %b2 = worker.extract_bug(%r2) {severity = #worker<severity minor>}
            : (!worker.test_result<fail>) -> !worker.bug<minor>
    %c4 = worker.debug(%c3, %b2) : (!worker.commit, !worker.bug<minor>) -> !worker.commit
    // More meetings.
    manager.meeting(%alice) {duration_minutes = 60 : i64}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%alice) {duration_minutes = 60 : i64}
      : (!manager.employee<senior>) -> ()
    %c5 = worker.code(%alice, %t3) : (!manager.employee<senior>, !jira.ticket<minor>) -> !worker.commit
    %c6 = worker.code(%alice, %t4) : (!manager.employee<senior>, !jira.ticket<critical>) -> !worker.commit

    // CHECK: worker morale critically low
    // CHECK: inserted worker.vacation(5 days)

    return
  }

  // DOUBLE: burnout-prevention: inserted {{[0-9]+}} vacation(s)
  // Proves that --ffast-coffee + second pass catches the additional drain.
  func.func @fast_coffee_burnout_demo() {
    %budget = "manager.budget"() : () -> !manager.budget
    %bob = manager.hire(%budget) {role = #manager<role junior>, name = "Bob"}
             : (!manager.budget) -> !manager.employee<junior>
    %t = jira.create_ticket {title = "Fix prod", priority = #jira<priority blocker>}
           : () -> !jira.ticket<blocker>
    %c1 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c2 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c3 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c4 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c5 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c6 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c7 = worker.code(%bob, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    return
  }

  // burnout-prevention summary
  // CHECK: burnout-prevention:
}
