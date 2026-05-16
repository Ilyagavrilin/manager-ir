// RUN: manager-opt %s --meeting-overhead 2>&1 | FileCheck %s
// RUN: manager-opt %s --eliminate-redundant-meetings --meeting-overhead 2>&1 \
// RUN:   | FileCheck %s --check-prefix=AFTER

// Tests meeting overhead analysis and the redundant meeting eliminator.
//
// Setup: 3 engineers, 4 meetings (2 large, 2 back-to-back), 2 code ops.
// Expected overhead: very high; several meetings eliminated.

// CHECK: meeting-overhead: {{[0-9]+}} meetings
// CHECK: your engineers are mostly in meetings

// After elimination:
// AFTER: meetings-eliminated: removed {{[0-9]+}}

module {
  func.func @meeting_hell() {
    %budget = "manager.budget"() : () -> !manager.budget
    %alice   = manager.hire(%budget) {role = #manager<role senior>} : (!manager.budget) -> !manager.employee<senior>
    %bob     = manager.hire(%budget) {role = #manager<role mid>}    : (!manager.budget) -> !manager.employee<mid>
    %charlie = manager.hire(%budget) {role = #manager<role junior>} : (!manager.budget) -> !manager.employee<junior>
    %diana   = manager.hire(%budget) {role = #manager<role staff>}  : (!manager.budget) -> !manager.employee<staff>
    %eve     = manager.hire(%budget) {role = #manager<role mid>}    : (!manager.budget) -> !manager.employee<mid>
    %frank   = manager.hire(%budget) {role = #manager<role junior>} : (!manager.budget) -> !manager.employee<junior>

    // Meeting 1: 6 attendees, no agenda. Will be eliminated (>5 attendees).
    // CHECK: no agenda
    // AFTER: removing meeting with 6 attendees
    manager.meeting(%alice, %bob, %charlie, %diana, %eve, %frank)
      {duration_minutes = 90 : i64}
      : (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<junior>,
         !manager.employee<staff>, !manager.employee<mid>, !manager.employee<junior>) -> ()

    // Meeting 2: back-to-back with meeting 1, no productive work between.
    // AFTER: back-to-back meeting detected
    manager.meeting(%alice, %bob, %charlie)
      {duration_minutes = 60 : i64, agenda = "debrief the previous meeting"}
      : (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<junior>) -> ()

    // Some actual work (too little).
    %task = jira.create_ticket {title = "Do the thing", priority = #jira<priority major>}
              : () -> !jira.ticket<major>
    %commit = worker.code(%alice, %task)
                : (!manager.employee<senior>, !jira.ticket<major>) -> !worker.commit

    // Meeting 3: planning for tomorrow's meetings.
    manager.meeting(%alice, %bob)
      {duration_minutes = 45 : i64, agenda = "plan next week's meetings"}
      : (!manager.employee<senior>, !manager.employee<mid>) -> ()

    // Meeting 4: 7 attendees. Also eliminated.
    // AFTER: removing meeting with 7 attendees
    manager.meeting(%alice, %bob, %charlie, %diana, %eve, %frank, %alice)
      {duration_minutes = 60 : i64, agenda = "company all-hands"}
      : (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<junior>,
         !manager.employee<staff>, !manager.employee<mid>, !manager.employee<junior>,
         !manager.employee<senior>) -> ()

    return
  }

  // Verify the summary diagnostic.
  // CHECK: meeting-overhead: {{.*}}%
}
