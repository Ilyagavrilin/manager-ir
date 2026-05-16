// RUN: manager-opt %s --dev-cycle-detect 2>&1 | FileCheck %s
//
// Tests the DevCycle™ detector on three distinct cycle shapes:
//   1. The classic bug-fix loop (code → test → bug → ticket → debug)
//   2. The zombie ticket (create → close → reopen → close → reopen)
//   3. A pivot-heavy module (not a cycle per se, but noted by the pass)

// CHECK: [DevCycle #{{[0-9]+}}]
// CHECK: cycle length

module {
  //===--------------------------------------------------------------------===//
  // Test 1: Classic DevCycle™
  // code → test(fail) → extract_bug → create_ticket → assign → debug → code
  //===--------------------------------------------------------------------===//
  func.func @classic_dev_cycle() {
    %budget = "manager.budget"() : () -> !manager.budget
    %bob = manager.hire(%budget) {role = #manager<role junior>, name = "Bob"}
             : (!manager.budget) -> !manager.employee<junior>

    %ticket = jira.create_ticket {title = "Add button", priority = #jira<priority major>}
                : () -> !jira.ticket<major>
    %assigned = jira.assign(%ticket, %bob)
                  : (!jira.ticket<major>, !manager.employee<junior>)
                  -> !jira.ticket<major>

    // Phase 1: Code it
    // CHECK: DevCycle™ — engineer trapped
    %commit_v1 = worker.code(%bob, %assigned)
                   : (!manager.employee<junior>, !jira.ticket<major>) -> !worker.commit

    // Phase 2: Test it (it fails)
    %result_v1 = worker.test(%commit_v1) : (!worker.commit) -> !worker.test_result<fail>

    // Phase 3: Extract the bug
    %bug = worker.extract_bug(%result_v1) {severity = #worker<severity major>}
             : (!worker.test_result<fail>) -> !worker.bug<major>

    // Phase 4: File a ticket
    %bug_ticket = jira.create_ticket {
                    title = "Button is broken",
                    priority = #jira<priority critical>,
                    from_bug
                  } : () -> !jira.ticket<critical>
    %bug_assigned = jira.assign(%bug_ticket, %bob)
                      : (!jira.ticket<critical>, !manager.employee<junior>)
                      -> !jira.ticket<critical>

    // Phase 5: Debug (may introduce new bugs — completing the cycle)
    %commit_v2 = worker.debug(%commit_v1, %bug)
                   : (!worker.commit, !worker.bug<major>) -> !worker.commit

    // Phase 6: Test again... (and we're back in the cycle)
    %result_v2 = worker.test(%commit_v2) : (!worker.commit) -> !worker.test_result<fail>
    %bug2 = worker.extract_bug(%result_v2) {severity = #worker<severity minor>}
              : (!worker.test_result<fail>) -> !worker.bug<minor>

    // Close the ticket optimistically
    %closed = jira.close_ticket(%bug_assigned) {comment = "Fixed (hopefully)"}
                : (!jira.ticket<critical>) -> !jira.closed_ticket<critical, reopen_count: 0>

    return
  }

  //===--------------------------------------------------------------------===//
  // Test 2: Zombie ticket cycle
  // create → close → reopen → close → reopen → ...
  //===--------------------------------------------------------------------===//
  func.func @zombie_ticket() {
    // CHECK: ZombieCycle™
    // CHECK: Oh no.
    %t = jira.create_ticket {title = "Fix memory leak", priority = #jira<priority major>}
           : () -> !jira.ticket<major>

    // First close (too early)
    %t_closed1 = jira.close_ticket(%t) {comment = "Fixed"}
                   : (!jira.ticket<major>) -> !jira.closed_ticket<major, reopen_count: 0>

    // First reopen (prod is down)
    // CHECK: Oh no.
    %t_open1 = jira.reopen_ticket(%t_closed1) {reason = "still leaking in prod"}
                 : (!jira.closed_ticket<major, reopen_count: 0>) -> !jira.ticket<major>

    // Second close (more optimistically)
    %t_closed2 = jira.close_ticket(%t_open1) {comment = "Fixed for real this time"}
                   : (!jira.ticket<major>) -> !jira.closed_ticket<major, reopen_count: 1>

    // Second reopen
    // CHECK: Not again.
    %t_open2 = jira.reopen_ticket(%t_closed2) {reason = "customer reported it again"}
                 : (!jira.closed_ticket<major, reopen_count: 1>) -> !jira.ticket<major>

    // Third close
    %t_closed3 = jira.close_ticket(%t_open2)
                   : (!jira.ticket<major>) -> !jira.closed_ticket<major, reopen_count: 2>

    // Third reopen: ZOMBIE STATUS
    // CHECK: This ticket is now a zombie
    %t_open3 = jira.reopen_ticket(%t_closed3) {reason = "it was never actually fixed"}
                 : (!jira.closed_ticket<major, reopen_count: 2>) -> !jira.ticket<major>

    return
  }

  //===--------------------------------------------------------------------===//
  // Test 3: Pivot-heavy module
  // Multiple pivots; pass notes them.
  //===--------------------------------------------------------------------===//
  func.func @strategy_chaos() {
    // CHECK: pivot note: {{[0-9]+}} strategy pivots

    %s0 = "manager.strategy"() {revision = 0 : i32} : () -> !manager.strategy<rev: 0>

    %s1 = manager.pivot(%s0) {to = #manager<strategy ai_first>}
            : (!manager.strategy<rev: 0>) -> !manager.strategy<rev: 1>

    %s2 = manager.pivot(%s1) {to = #manager<strategy profitability>}
            : (!manager.strategy<rev: 1>) -> !manager.strategy<rev: 2>

    %s3 = manager.pivot(%s2) {to = #manager<strategy growth>}
            : (!manager.strategy<rev: 2>) -> !manager.strategy<rev: 3>

    // Fourth pivot: employees have stopped caring
    // CHECK: employees have stopped updating
    %s4 = manager.pivot(%s3) {to = #manager<strategy ai_first>}
            : (!manager.strategy<rev: 3>) -> !manager.strategy<rev: 4>

    return
  }
}
