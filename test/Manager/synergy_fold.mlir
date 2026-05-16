// RUN: manager-opt %s --synergy-fold 2>&1 | FileCheck %s
// RUN: manager-opt %s --synergy-fold | manager-opt --mlir-print-ir-after-all 2>&1 \
// RUN:   | FileCheck %s --check-prefix=IR

// Tests that manager.synergize is eliminated and its results replaced with inputs.

// CHECK: synergy-fold: removing manager.synergize

// After --synergy-fold, the IR should contain no synergize ops.
// IR-NOT: manager.synergize

module {
  func.func @synergy_is_not_real() {
    %budget = "manager.budget"() : () -> !manager.budget
    %alice = manager.hire(%budget) {role = #manager<role senior>}
               : (!manager.budget) -> !manager.employee<senior>
    %bob = manager.hire(%budget) {role = #manager<role junior>}
             : (!manager.budget) -> !manager.employee<junior>
    %charlie = manager.hire(%budget) {role = #manager<role mid>}
                 : (!manager.budget) -> !manager.employee<mid>

    // The synergy op: claims to produce value by combining employees.
    // It doesn't. The pass knows.
    // CHECK: synergy-fold: removing manager.synergize
    // CHECK: 0 synergy was applied
    %team:3 = manager.synergize(%alice, %bob, %charlie)
                : (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<mid>)
                -> (!manager.employee<senior>, !manager.employee<junior>, !manager.employee<mid>)

    // These uses of the synergized values will now directly use %alice, %bob, %charlie.
    %rating_alice   = manager.quarterly_review(%team#0) : (!manager.employee<senior>) -> i64
    %rating_bob     = manager.quarterly_review(%team#1) : (!manager.employee<junior>) -> i64
    %rating_charlie = manager.quarterly_review(%team#2) : (!manager.employee<mid>)    -> i64

    // Nested synergy: synergize the already-synergized team.
    // After one pass, %team#0 == %alice etc., so this becomes synergize(%alice, %bob)
    // which is also eliminated.
    // CHECK: synergy-fold: removing manager.synergize
    %mgmt:2 = manager.synergize(%team#0, %team#1)
                : (!manager.employee<senior>, !manager.employee<junior>)
                -> (!manager.employee<senior>, !manager.employee<junior>)

    return
  }

  // CHECK: synergy-fold: eliminated 2 manager.synergize op(s)
  // CHECK: all synergy removed; IR is now grounded in reality
}
