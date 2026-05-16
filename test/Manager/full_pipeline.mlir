// RUN: manager-opt %s \
// RUN:   --synergy-fold \
// RUN:   --eliminate-redundant-meetings \
// RUN:   --sprint-realism \
// RUN:   --burnout-prevention \
// RUN:   --ffast-coffee \
// RUN:   --dev-cycle-detect \
// RUN:   --caffeine-toxicity \
// RUN:   --meeting-overhead \
// RUN:   2>&1 | FileCheck %s
//
// The "Sprint from Hell" — full pipeline demo.
// Demonstrates every dialect and every pass in one program.
//
// Expected output (in order):
//   1. synergy-fold removes the synergize
//   2. eliminate-redundant-meetings fires on the 6-person kickoff
//   3. sprint-realism cuts story point estimates
//   4. burnout-prevention inserts a vacation
//   5. ffast-coffee injects caffeine
//   6. dev-cycle-detect finds the bug loop
//   7. caffeine-toxicity reports danger zone
//   8. meeting-overhead reports high overhead

// CHECK: synergy-fold: removing manager.synergize
// CHECK: eliminate-redundant-meetings: removing meeting with 6 attendees
// CHECK: sprint-realism: {{[0-9]+}} pts →
// CHECK: burnout-prevention: inserted worker.vacation
// CHECK: ☕ --ffast-coffee enabled
// CHECK: DevCycle
// CHECK: DANGER ZONE
// CHECK: meeting-overhead

module {
  func.func @sprint_from_hell() {
    // ── Staffing ───────────────────────────────────────────────────────────
    %budget = "manager.budget"() : () -> !manager.budget
    %alice  = manager.hire(%budget) {role = #manager<role senior>, name = "Alice"}
                : (!manager.budget) -> !manager.employee<senior>
    %bob    = manager.hire(%budget) {role = #manager<role junior>, name = "Bob"}
                : (!manager.budget) -> !manager.employee<junior>
    %intern = manager.hire(%budget) {role = #manager<role intern>,  name = "Chad"}
                : (!manager.budget) -> !manager.employee<intern>

    // Synergy (will be folded to nothing).
    %team:3 = manager.synergize(%alice, %bob, %intern)
                : (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>)
                -> (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>)

    // ── Strategy ──────────────────────────────────────────────────────────
    %s0 = "manager.strategy"() {revision = 0 : i32} : () -> !manager.strategy<rev: 0>
    %s1 = manager.pivot(%s0) {to = #manager<strategy ai_first>}
            : (!manager.strategy<rev: 0>) -> !manager.strategy<rev: 1>

    // ── Kickoff meeting: 6 people, no agenda (ELIMINATED) ─────────────────
    manager.meeting(%team#0, %team#1, %team#2, %alice, %bob, %alice)
      {duration_minutes = 90 : i64}
      : (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<intern>,
         !manager.employee<senior>, !manager.employee<junior>, !manager.employee<senior>) -> ()

    // ── Sprint ─────────────────────────────────────────────────────────────
    manager.sprint name = "Sprint 42" capacity = 20 pts, duration = 14 days -> () {

      // Jira ticket (blocker, naturally).
      %feature = jira.create_ticket {
                   title    = "Add AI to everything (it's in the strategy)",
                   priority = #jira<priority blocker>
                 } : () -> !jira.ticket<blocker>
      %assigned = jira.assign(%feature, %bob)
                    : (!jira.ticket<blocker>, !manager.employee<junior>)
                    -> !jira.ticket<blocker>

      // Estimate: 13 pts. After --sprint-realism: becomes 8 pts.
      %est = jira.estimate(%assigned) {points = 13 : i64}
               : (!jira.ticket<blocker>) -> !jira.story_points<13pts>

      // Bob codes (--ffast-coffee will insert caffeinate before this).
      %commit1 = worker.code(%bob, %assigned)
                   : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit

      // Test fails (it usually does).
      %result1 = worker.test(%commit1) : (!worker.commit) -> !worker.test_result<fail>
      %bug1 = worker.extract_bug(%result1) {severity = #worker<severity major>}
                : (!worker.test_result<fail>) -> !worker.bug<major>

      // Bug ticket (DevCycle begins here).
      %bug_ticket = jira.create_ticket {
                      title    = "AI feature breaks login",
                      priority = #jira<priority critical>,
                      from_bug
                    } : () -> !jira.ticket<critical>
      %bug_assigned = jira.assign(%bug_ticket, %bob)
                        : (!jira.ticket<critical>, !manager.employee<junior>)
                        -> !jira.ticket<critical>

      // Bob debugs (more caffeine injected here too by --ffast-coffee).
      %commit2 = worker.debug(%commit1, %bug1)
                   : (!worker.commit, !worker.bug<major>) -> !worker.commit

      // Test again — still failing (this is the cycle).
      %result2 = worker.test(%commit2) : (!worker.commit) -> !worker.test_result<fail>
      %bug2 = worker.extract_bug(%result2) {severity = #worker<severity minor>}
                : (!worker.test_result<fail>) -> !worker.bug<minor>

      // Close (optimistically).
      %closed = jira.close_ticket(%bug_assigned) {comment = "should be fine"}
                  : (!jira.ticket<critical>)
                  -> !jira.closed_ticket<critical, reopen_count: 0>

      // Alice reviews (not in a great mood).
      %reviewed, %approved = worker.code_review(%commit2, %alice)
                               : (!worker.commit, !manager.employee<senior>)
                               -> (!worker.commit, i1)

      // A "quick sync" meeting (2 attendees — small enough to keep).
      manager.meeting(%alice, %bob)
        {duration_minutes = 30 : i64, agenda = "discuss the infinite loop we're in"}
        : (!manager.employee<senior>, !manager.employee<junior>) -> ()

      manager.sprint_end [%reviewed] : [!worker.commit]
    }

    // ── Post-sprint: Quarterly review ─────────────────────────────────────
    // Rating unrelated to the chaos above.
    %bob_rating   = manager.quarterly_review(%bob)   : (!manager.employee<junior>) -> i64
    %alice_rating = manager.quarterly_review(%alice) : (!manager.employee<senior>) -> i64

    // ── Roadmap (4 quarters, confidence decays) ────────────────────────────
    %roadmap = manager.roadmap(%s1) {num_quarters = 4 : i64}
                 : (!manager.strategy<rev: 1>) -> !manager.promise<due: 8, confidence: 15>

    return
  }
}
