// RUN: manager-opt %s --dev-cycle-detect --caffeine-toxicity --meeting-overhead 2>&1 | FileCheck %s
// RUN: manager-opt %s --ffast-coffee --synergy-fold --eliminate-redundant-meetings -o %t
// RUN: FileCheck %s --input-file=%t --check-prefix=OPT

// CHECK: warning: DevCycle™ detected
// CHECK: caffeine-toxicity: danger zone entered
// CHECK: meeting-overhead: meeting overhead:

// The sprint from hell. A complete demonstration of the Manager-MLIR pipeline.

module {
  func.func @sprint_from_hell() {
    // ── Staffing ───────────────────────────────────────────────────────────
    %budget   = manager.hire_budget(100000 : i64) : () -> !manager.budget
    %alice    = manager.hire(%budget) {role = #manager<role senior>, name = "Alice"}
                  : (!manager.budget) -> !manager.employee<senior>
    %bob      = manager.hire(%budget) {role = #manager<role junior>, name = "Bob"}
                  : (!manager.budget) -> !manager.employee<junior>
    %intern   = manager.hire(%budget) {role = #manager<role intern>, name = "Chad"}
                  : (!manager.budget) -> !manager.employee<intern>

    // OPT-NOT: manager.synergize
    %team:3   = manager.synergize(%alice, %bob, %intern)
                  : (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>)
                  -> (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>)

    // ── Sprint planning meeting (6 people = eliminated by --eliminate-redundant-meetings) ─
    // OPT-NOT: manager.meeting
    manager.meeting(%team#0, %team#1, %team#2, %alice, %bob)
      {duration_minutes = 90 : i64, agenda = "planning (probably)")
      : (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>,
         !manager.employee<senior>, !manager.employee<junior>) -> ()

    // ── Sprint ─────────────────────────────────────────────────────────────
    manager.sprint name = "Sprint 42" capacity = 20 pts, duration = 14 days -> () {

      // Bob creates a ticket for a "quick" feature
      %t_feature = jira.create_ticket {
                     title    = "Add dark mode (should be 2 hours max)",
                     priority = #jira<priority blocker>
                   } : () -> !jira.ticket<blocker>
      // CHECK: warning: blocker priority: are you sure? (everyone files blockers)

      %t_assigned = jira.assign(%t_feature, %bob)
                      : (!jira.ticket<blocker>, !manager.employee<junior>) -> !jira.ticket<blocker>
      %estimate   = jira.estimate(%t_assigned) {points = 3 : i64}
                      : (!jira.ticket<blocker>) -> !jira.story_points<3pts>
      // After --sprint-realism: becomes 2pts

      // Bob gets caffeinated (manually this time; --ffast-coffee would add more)
      %espresso   = worker.caffeine_dose(63 : i64) : !worker.caffeine<63mg>
      %bob_w      = worker.caffeinate(%bob, %espresso)
                      : (!manager.employee<junior>, !worker.caffeine<63mg>)
                      -> !worker.human<junior>

      // Bob codes. (This is the entry point of the DevCycle™)
      %commit_v1  = worker.code(%bob_w, %t_assigned)
                      : (!worker.human<junior>, !jira.ticket<blocker>) -> !worker.commit

      // Tests run. They fail. They always fail on the first try.
      %test_v1    = worker.test(%commit_v1) : (!worker.commit) -> !worker.test_result<fail>
      // CHECK: (test produces fail result — DevCycle™ begins)

      %bug_v1     = worker.extract_bug(%test_v1) {severity = #worker<severity major>}
                      : (!worker.test_result<fail>) -> !worker.bug<major>

      // File a ticket. The cycle begins.
      %t_bug      = jira.create_ticket {
                      title    = "Dark mode breaks light mode",
                      priority = #jira<priority critical>,
                      from_bug
                    } : () -> !jira.ticket<critical>
      %t_bug_a    = jira.assign(%t_bug, %bob_w)
                      : (!jira.ticket<critical>, !worker.human<junior>) -> !jira.ticket<critical>

      // Alice does a code review (finds 12 nits)
      %code_review_result, %approved = worker.code_review(%commit_v1, %alice)
                                         {nit_threshold = 5 : i64}
                                         : (!worker.commit, !manager.employee<senior>)
                                         -> (!worker.commit, i1)

      // Bob debugs. Introduces one new bug (statistically expected).
      %commit_v2  = worker.debug(%commit_v1, %bug_v1)
                      : (!worker.commit, !worker.bug<major>) -> !worker.commit

      // Tests again. Still fail. Welcome to the cycle.
      %test_v2    = worker.test(%commit_v2) : (!worker.commit) -> !worker.test_result<fail>
      %bug_v2     = worker.extract_bug(%test_v2) {severity = #worker<severity minor>}
                      : (!worker.test_result<fail>) -> !worker.bug<minor>

      // CHECK: warning: DevCycle™ detected — programmer trapped in eternal loop
      // CHECK:   cycle: worker.code → worker.test → worker.extract_bug → jira.create_ticket
      // CHECK:          → jira.assign → worker.debug → (back to worker.code)

      // Close the bug ticket (optimistically)
      %closed_bug = jira.close_ticket(%t_bug_a) {comment = "Fixed? I think?"}
                      : (!jira.ticket<critical>) -> !jira.closed_ticket<critical, reopen_count: 0>

      // Reopen because prod is broken
      %t_bug_r1   = jira.reopen_ticket(%closed_bug) {reason = "works on my machine not on prod"}
                      : (!jira.closed_ticket<critical, reopen_count: 0>) -> !jira.ticket<critical>
      // CHECK: Oh no.

      // A pointless meeting to "sync up" on the bug
      manager.meeting(%alice, %bob_w) {duration_minutes = 30 : i64}
        : (!manager.employee<senior>, !worker.human<junior>) -> ()

      // Sprint end — some things were done, most were not
      manager.sprint_end [%commit_v2] : [!worker.commit]
    }

    // Quarterly review: Bob gets 3/5 despite the DevCycle™
    %rating = manager.quarterly_review(%bob)
                : (!manager.employee<junior>) -> i64
    // rating = 3 (vibes-based; unrelated to the above chaos)

    return
  }
}
