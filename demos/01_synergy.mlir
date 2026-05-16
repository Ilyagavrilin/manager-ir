// Demo 01: Synergy Folding
//
// manager.synergize claims to unlock team potential by combining employees.
// The optimizer disagrees. --synergy-fold eliminates all synergize ops and
// replaces their results with the original inputs. Zero synergy. As expected.
//
// Run: manager-opt %s --synergy-fold 2>&1

module {
  func.func @synergy_is_not_real() {
    %budget = manager.budget : !manager.budget

    %alice   = manager.hire(%budget) {role = senior, name = "Alice"}
                 : (!manager.budget) -> !manager.employee<senior>
    %bob     = manager.hire(%budget) {role = mid,    name = "Bob"}
                 : (!manager.budget) -> !manager.employee<mid>
    %charlie = manager.hire(%budget) {role = junior, name = "Charlie"}
                 : (!manager.budget) -> !manager.employee<junior>

    // Three layers of synergy. Each one does nothing.
    // The optimizer will peel them all in a single greedy pass.
    %s1:3 = manager.synergize(%alice, %bob, %charlie)
              : (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<junior>)
             -> (!manager.employee<senior>, !manager.employee<mid>, !manager.employee<junior>)

    %s2:2 = manager.synergize(%s1#0, %s1#1)
              : (!manager.employee<senior>, !manager.employee<mid>)
             -> (!manager.employee<senior>, !manager.employee<mid>)

    %s3:2 = manager.synergize(%s2#0, %s1#2)
              : (!manager.employee<senior>, !manager.employee<junior>)
             -> (!manager.employee<senior>, !manager.employee<junior>)

    // After --synergy-fold, all three synergize ops vanish.
    // %s3#0 == %alice, %s3#1 == %charlie — the IR sees through the theatre.
    %_r1 = manager.quarterly_review(%s3#0) : (!manager.employee<senior>) -> i64
    %_r2 = manager.quarterly_review(%s3#1) : (!manager.employee<junior>) -> i64

    return
  }
}
