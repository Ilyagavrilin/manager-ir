// Demo 04: Meeting Hell — EliminateRedundantMeetings Pass
//
// manager.meeting ops drain worker morale at -3 each (same as worker.debug).
// EliminateRedundantMeetings detects back-to-back meetings with no intervening
// code/debug work, merges them, and emits escalating diagnostics.
//
// Run: manager-opt %s --eliminate-redundant-meetings 2>&1

module {
  func.func @wednesday() {
    %budget = manager.budget : !manager.budget
    %frank = manager.hire(%budget) {role = senior, name = "Frank"}
               : (!manager.budget) -> !manager.employee<senior>
    %grace = manager.hire(%budget) {role = mid,    name = "Grace"}
               : (!manager.budget) -> !manager.employee<mid>

    // Morning block: four consecutive meetings, zero code written.
    // The pass will merge these and note the total time lost.
    manager.meeting(%frank) {duration_minutes = 30 : i64, agenda = "standup"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%frank) {duration_minutes = 60 : i64, agenda = "sprint planning"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%frank) {duration_minutes = 60 : i64, agenda = "backlog refinement"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%frank) {duration_minutes = 90 : i64, agenda = "roadmap sync"}
      : (!manager.employee<senior>) -> ()

    // One actual ticket to justify Frank's existence.
    %t = jira.create_ticket {title = "Update README", priority = minor}
           : () -> !jira.ticket<minor>
    %c = worker.code(%frank, %t) : (!manager.employee<senior>, !jira.ticket<minor>) -> !worker.commit

    // Afternoon block: three more meetings.
    // Grace is also here; her morale drains too.
    manager.meeting(%frank) {duration_minutes = 60 : i64, agenda = "architecture review"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%grace) {duration_minutes = 60 : i64, agenda = "1:1"}
      : (!manager.employee<mid>) -> ()
    manager.meeting(%frank) {duration_minutes = 30 : i64, agenda = "post-mortem"}
      : (!manager.employee<senior>) -> ()
    manager.meeting(%grace) {duration_minutes = 45 : i64, agenda = "retrospective"}
      : (!manager.employee<mid>) -> ()

    return
  }
}
