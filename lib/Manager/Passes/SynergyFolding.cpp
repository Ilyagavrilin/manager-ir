//===- SynergyFolding.cpp - Synergy Op Elimination Pass -------------------===//
//
// Removes manager.synergize ops by replacing all uses of their results with
// the original inputs. Synergy does not exist. The optimizer knows.
//
// Implementation: register the fold() defined on SynergizeOp (which already
// returns the inputs as its results) and run greedy canonicalization.
//
// The pass exists as a named pass — rather than being subsumed into
// --canonicalize — because:
//   1. You want to see exactly how many synergize ops existed.
//   2. The diagnostic output is satisfying.
//   3. It serves as documentation that management demanded synergy and the
//      compiler responded by erasing it.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"

#include "mlir/IR/PatternMatch.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"

using namespace mlir;

namespace {

//===----------------------------------------------------------------------===//
// SynergyFold pattern: wrap the op's fold() method as a rewrite pattern
//===----------------------------------------------------------------------===//

/// Matches any manager.synergize op and replaces its results with its inputs.
/// This is the compiler equivalent of a performance review that reads
/// "shows good collaboration" but results in no measurable output.
struct SynergizePattern : public OpRewritePattern<manager::SynergizeOp> {
  explicit SynergizePattern(MLIRContext *ctx)
      : OpRewritePattern<manager::SynergizeOp>(ctx, /*benefit=*/1) {}

  LogicalResult matchAndRewrite(manager::SynergizeOp synOp,
                                PatternRewriter &rewriter) const override {
    // Replace each synergized result with the corresponding original employee.
    // If the number of results doesn't match operands, something is very wrong
    // (beyond the usual level of wrong in this codebase).
    if (synOp.getEmployees().size() != synOp.getSynergized().size())
      return failure();

    synOp.emitRemark()
        << "synergy-fold: removing manager.synergize — "
           "0 synergy was applied (expected); "
           "employees redirected to their original values";

    rewriter.replaceOp(synOp, synOp.getEmployees());
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pass implementation
//===----------------------------------------------------------------------===//

struct SynergyFoldingPass
    : public mlir::manager::impl::SynergyFoldingPassBase<SynergyFoldingPass> {

  void runOnOperation() override {
    func::FuncOp func = getOperation();
    MLIRContext *ctx  = func.getContext();

    // Count before.
    int64_t before = 0;
    func.walk([&](manager::SynergizeOp) { ++before; });

    if (before == 0) {
      func.emitRemark("synergy-fold: no manager.synergize ops found — "
                      "this team has already achieved the local optimum of "
                      "not using synergy language");
      return;
    }

    // Run the fold pattern.
    RewritePatternSet patterns(ctx);
    patterns.add<SynergizePattern>(ctx);

    if (failed(applyPatternsAndFoldGreedily(func, std::move(patterns)))) {
      func.emitError("synergy-fold: failed to eliminate synergize ops — "
                     "ironic, since synergy was never real to begin with");
      return signalPassFailure();
    }

    // Count after.
    int64_t after = 0;
    func.walk([&](manager::SynergizeOp) { ++after; });
    numSynergizeOpsRemoved = before - after;

    func.emitRemark()
        << "synergy-fold: eliminated " << numSynergizeOpsRemoved
        << " manager.synergize op(s) — "
        << (numSynergizeOpsRemoved == before
                ? "all synergy removed; IR is now grounded in reality"
                : "partial removal; some synergy persists (check loop nests)");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_SYNERGYFOLDINGPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass> mlir::manager::createSynergyFoldingPass() {
  return std::make_unique<SynergyFoldingPass>();
}
