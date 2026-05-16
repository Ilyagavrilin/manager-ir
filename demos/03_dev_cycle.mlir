// Demo 03: The DevCycle™ — Zombie Tickets and Eternal Loops
//
// DevCycleDetectorPass performs Tarjan's SCC over the semantic dependency graph
// of jira.reopen_ticket ops. A ticket reopened enough times becomes a zombie:
// it cannot be killed, it will live in the backlog forever.
//
// Run: manager-opt %s --dev-cycle-detector 2>&1

module {
  func.func @the_eternal_bug() {
    %budget = manager.budget : !manager.budget
    %alice = manager.hire(%budget) {role = senior, name = "Alice"}
               : (!manager.budget) -> !manager.employee<senior>

    // A critical bug, filed with maximum urgency.
    %t = jira.create_ticket {title = "Login broken in prod", priority = blocker}
           : () -> !jira.ticket<blocker>

    %est  = jira.estimate(%t) {points = 3 : i64}
              : (!jira.ticket<blocker>) -> !jira.estimated_ticket<3>

    // Assign it to Alice. She's senior. She can handle it.
    %assigned = jira.assign(%alice, %t) : (!manager.employee<senior>, !jira.ticket<blocker>)
                  -> !jira.assigned_ticket

    // Alice fixes it. Ticket closed.
    %closed = jira.close_ticket(%assigned) : (!jira.assigned_ticket) -> !jira.closed_ticket<0>

    // "Actually it's still broken in Safari."
    %reopen1 = jira.reopen_ticket(%closed) {reason = "Still broken in Safari"}
                 : (!jira.closed_ticket<0>) -> !jira.ticket<blocker>

    %assigned2 = jira.assign(%alice, %reopen1) : (!manager.employee<senior>, !jira.ticket<blocker>)
                   -> !jira.assigned_ticket
    %closed2 = jira.close_ticket(%assigned2) : (!jira.assigned_ticket) -> !jira.closed_ticket<1>

    // "And on mobile."
    %reopen2 = jira.reopen_ticket(%closed2) {reason = "And on mobile"}
                 : (!jira.closed_ticket<1>) -> !jira.ticket<blocker>

    %assigned3 = jira.assign(%alice, %reopen2) : (!manager.employee<senior>, !jira.ticket<blocker>)
                   -> !jira.assigned_ticket
    %closed3 = jira.close_ticket(%assigned3) : (!jira.assigned_ticket) -> !jira.closed_ticket<2>

    // At reopen_count=2, the pass emits the zombie warning.
    // "Works on my machine" does not count as a fix.
    %zombie = jira.reopen_ticket(%closed3) {reason = "Works on my machine?"}
                : (!jira.closed_ticket<2>) -> !jira.ticket<blocker>

    return
  }
}
