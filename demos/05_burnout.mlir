// Demo 05: Burnout Prevention
//
// BurnoutPreventionPass tracks morale per worker.human Value. Each op costs:
//   worker.code        -2     worker.debug       -3
//   worker.code_review -2     worker.rant        -5
//   worker.slack       +1     worker.vacation   +15
//   manager.meeting    -3
//
// When morale drops to or below `burnoutThreshold` (default 20), the pass
// inserts a worker.vacation before the triggering op and rewires forward uses.
//
// Run: manager-opt %s --burnout-prevention 2>&1

module {
  func.func @crunch_month() {
    %budget = manager.budget : !manager.budget

    %henry = manager.hire(%budget) {role = mid, name = "Henry"}
               : (!manager.budget) -> !manager.employee<mid>

    %t1 = jira.create_ticket {title = "Performance regression", priority = critical}
            : () -> !jira.ticket<critical>
    %t2 = jira.create_ticket {title = "New dashboard",          priority = major}
            : () -> !jira.ticket<major>
    %t3 = jira.create_ticket {title = "CI flake",               priority = minor}
            : () -> !jira.ticket<minor>

    // Morale starts at 100. Watch it drain.
    // Meetings x4 = -12, code x6 = -12, debug x3 = -9, review x2 = -4, rant x1 = -5
    // Total drain = -42. Morale at trigger ≈ 58. Then further ops push it below 20.

    manager.meeting(%henry) {duration_minutes = 60 : i64, agenda = "incident review"} : (!manager.employee<mid>) -> ()
    manager.meeting(%henry) {duration_minutes = 60 : i64, agenda = "planning"}        : (!manager.employee<mid>) -> ()

    %c1 = worker.code(%henry, %t1) : (!manager.employee<mid>, !jira.ticket<critical>) -> !worker.commit
    %c2 = worker.code(%henry, %t1) : (!manager.employee<mid>, !jira.ticket<critical>) -> !worker.commit

    %r1 = worker.test(%c1) : (!worker.commit) -> !worker.test_result<fail>
    %b1 = worker.extract_bug(%r1) {severity = critical}
            : (!worker.test_result<fail>) -> !worker.bug<critical>
    %c3 = worker.debug(%c1, %b1) : (!worker.commit, !worker.bug<critical>) -> !worker.commit

    %cr = worker.code_review(%c2) : (!worker.commit) -> !worker.reviewed_commit
    %_  = worker.code_review(%c3) : (!worker.commit) -> !worker.reviewed_commit

    manager.meeting(%henry) {duration_minutes = 90 : i64, agenda = "roadmap"} : (!manager.employee<mid>) -> ()
    manager.meeting(%henry) {duration_minutes = 60 : i64, agenda = "1:1"}     : (!manager.employee<mid>) -> ()

    %c4  = worker.code(%henry, %t2) : (!manager.employee<mid>, !jira.ticket<major>) -> !worker.commit
    %c5  = worker.code(%henry, %t2) : (!manager.employee<mid>, !jira.ticket<major>) -> !worker.commit
    %c6  = worker.code(%henry, %t3) : (!manager.employee<mid>, !jira.ticket<minor>) -> !worker.commit

    %r2  = worker.test(%c4) : (!worker.commit) -> !worker.test_result<fail>
    %b2  = worker.extract_bug(%r2) {severity = major}
             : (!worker.test_result<fail>) -> !worker.bug<major>
    %c7  = worker.debug(%c4, %b2) : (!worker.commit, !worker.bug<major>) -> !worker.commit
    %c8  = worker.debug(%c5, %b2) : (!worker.commit, !worker.bug<major>) -> !worker.commit

    // The rant is the final straw: -5 morale.
    // After this, BurnoutPreventionPass inserts a vacation and the pass emits a remark.
    worker.rant(%henry) {topic = "why is there no MLIR dialect for sleep"}
      : (!manager.employee<mid>) -> ()

    return
  }
}
