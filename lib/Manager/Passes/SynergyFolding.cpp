//===- SynergyFolding.cpp - Synergy Elimination Pass ----------------------===//
//
// Removes manager.synergize by replacing all result uses with the original
// inputs. Synergy adds nothing. The optimizer knows. The pass says so loudly.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"

#include "mlir/IR/PatternMatch.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"

using namespace mlir;

#define GEN_PASS_DEF_SYNERGYFOLDINGPASS
#include "Manager/ManagerPasses.h.inc"

namespace {

struct SynergizePattern : OpRewritePattern<manager::SynergizeOp> {
  explicit SynergizePattern(MLIRContext *ctx) : OpRewritePattern(ctx, 1) {}

  LogicalResult matchAndRewrite(manager::SynergizeOp op,
                                PatternRewriter &rw) const override {
    if (op.getEmployees().size() != op.getSynergized().size())
      return failure();

    op.emitRemark() << "synergy-fold: removing manager.synergize — "
                       "0 synergy applied (expected)";
    rw.replaceOp(op, op.getEmployees());
    return success();
  }
};

struct SynergyFoldingPass
    : public mlir::manager::impl::SynergyFoldingPassBase<SynergyFoldingPass> {

  void runOnOperation() override {
    func::FuncOp func = getOperation();
    MLIRContext *ctx  = func.getContext();

    int64_t before = 0;
    func.walk([&](manager::SynergizeOp) { ++before; });

    if (before == 0) {
      func.emitRemark("synergy-fold: no manager.synergize ops — "
                      "this team has already achieved zero-synergy IR");
      return;
    }

    RewritePatternSet patterns(ctx);
    patterns.add<SynergizePattern>(ctx);

    if (failed(applyPatternsAndFoldGreedily(func, std::move(patterns)))) {
      func.emitError("synergy-fold: rewriter failed");
      return signalPassFailure();
    }

    int64_t after = 0;
    func.walk([&](manager::SynergizeOp) { ++after; });
    numSynergizeOpsRemoved = before - after;

    func.emitRemark()
        << "synergy-fold: eliminated " << numSynergizeOpsRemoved
        << " op(s) — IR is now grounded in reality";
  }
};

} // anonymous namespace

std::unique_ptr<mlir::Pass> mlir::manager::createSynergyFoldingPass() {
  return std::make_unique<SynergyFoldingPass>();
}
