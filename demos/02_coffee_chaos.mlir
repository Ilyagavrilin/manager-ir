// Demo 02: --ffast-coffee + Caffeine Toxicity Analysis
//
// --ffast-coffee (CoffeeSpeculativeBoostPass) inserts a worker.caffeinate
// before every worker.code op. Great for throughput. Terrible for the worker.
//
// CaffeineToxicityAnalysis then walks the caffeine chain and warns when a
// worker is approaching the 400-800mg "danger zone" or exceeding it entirely.
//
// Run: manager-opt %s --ffast-coffee --caffeine-toxicity 2>&1

module {
  func.func @deadline_crunch() {
    %budget = manager.budget : !manager.budget

    %dave = manager.hire(%budget) {role = mid, name = "Dave"}
              : (!manager.budget) -> !manager.employee<mid>

    %t1 = jira.create_ticket {title = "Ship by Friday", priority = blocker}
            : () -> !jira.ticket<blocker>

    // Five back-to-back coding ops.
    // --ffast-coffee inserts 100mg caffeine before each one.
    // Total: 500mg — well inside the danger zone.
    // CaffeineToxicityAnalysis will flag it.
    %c1 = worker.code(%dave, %t1) : (!manager.employee<mid>, !jira.ticket<blocker>) -> !worker.commit
    %c2 = worker.code(%dave, %t1) : (!manager.employee<mid>, !jira.ticket<blocker>) -> !worker.commit
    %c3 = worker.code(%dave, %t1) : (!manager.employee<mid>, !jira.ticket<blocker>) -> !worker.commit
    %c4 = worker.code(%dave, %t1) : (!manager.employee<mid>, !jira.ticket<blocker>) -> !worker.commit
    %c5 = worker.code(%dave, %t1) : (!manager.employee<mid>, !jira.ticket<blocker>) -> !worker.commit

    return
  }

  func.func @truly_unsafe_mode() {
    %budget = manager.budget : !manager.budget

    %eve = manager.hire(%budget) {role = junior, name = "Eve (intern)"}
             : (!manager.budget) -> !manager.employee<junior>

    %t = jira.create_ticket {title = "Rewrite in Rust (by Monday)", priority = blocker}
           : () -> !jira.ticket<blocker>

    // Ten coding ops. With --ffast-coffee: 1000mg total.
    // Exceeds the 800mg chaos threshold. --safe-chaos (respectChaosLimit=true)
    // would stop inserting at op 8. Without it: full chaos unleashed.
    %c1  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c2  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c3  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c4  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c5  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c6  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c7  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c8  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c9  = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit
    %c10 = worker.code(%eve, %t) : (!manager.employee<junior>, !jira.ticket<blocker>) -> !worker.commit

    return
  }
}
