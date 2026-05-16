//===- SprintRealism.cpp - Sprint Story Point Realism Pass ----------------===//
//
// Divides all jira.estimate story point values by realismFactor (default 2.0)
// and rounds up to the nearest Fibonacci number.
//
// Also annotates manager.roadmap promises with decaying confidence per quarter:
//   Q1=70%  Q2=40%  Q3=20%  Q4+=5%
//
// The pass does not fix the underlying optimism. It adjusts the IR's
// self-description to be less embarrassing.
//
//===----------------------------------------------------------------------===//

#include "Jira/JiraDialect.h"
#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/PatternMatch.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"
#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

#include <cmath>

using namespace mlir;

namespace mlir::manager {
#define GEN_PASS_DEF_SPRINTREALISMPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

namespace mlir::manager {

static int64_t nearestFibonacci(double n) {
  constexpr int64_t kFib[] = {1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144};
  int64_t target = std::max<int64_t>(1, static_cast<int64_t>(std::ceil(n)));
  for (int64_t f : kFib)
    if (f >= target)
      return f;
  return target;
}

static int64_t roadmapConfidence(int64_t quarter) {
  constexpr int64_t kConf[] = {70, 40, 20, 5};
  return quarter < 4 ? kConf[quarter] : 1;
}

//===----------------------------------------------------------------------===//
// Pattern: rewrite jira.estimate with adjusted points
//===----------------------------------------------------------------------===//

struct EstimateRealismPattern : OpRewritePattern<jira::EstimateOp> {
  double factor;
  bool   verbose;

  EstimateRealismPattern(MLIRContext *ctx, double factor, bool verbose)
      : OpRewritePattern(ctx, 1), factor(factor), verbose(verbose) {}

  LogicalResult matchAndRewrite(jira::EstimateOp op,
                                PatternRewriter &rw) const override {
    int64_t original  = op.getPoints();
    int64_t realistic = nearestFibonacci(static_cast<double>(original) / factor);

    if (realistic == original)
      return failure();

    if (verbose)
      op.emitRemark() << "sprint-realism: " << original << " pts → "
                      << realistic << " pts (÷" << factor
                      << ", rounded to nearest Fibonacci)";

    rw.replaceOpWithNewOp<jira::EstimateOp>(
        op, jira::StoryPointsType::get(rw.getContext(), realistic),
        op.getTicket(), rw.getI64IntegerAttr(realistic));
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pass
//===----------------------------------------------------------------------===//

struct SprintRealismPass
    : public mlir::manager::impl::SprintRealismPassBase<SprintRealismPass> {
  using Base::Base;
  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    // ── Collect original points before rewriting ──────────────────────────
    int64_t originalTotalPts = 0;
    mod.walk([&](jira::EstimateOp op) { originalTotalPts += op.getPoints(); });

    // ── Adjust estimates ──────────────────────────────────────────────────
    RewritePatternSet patterns(ctx);
    patterns.add<EstimateRealismPattern>(ctx, realismFactor, emitPerEstimateNotes);

    if (failed(applyPatternsAndFoldGreedily(mod, std::move(patterns)))) {
      mod.emitError("sprint-realism: pattern application failed");
      return signalPassFailure();
    }

    // ── Compute stats on the adjusted estimates ───────────────────────────
    int64_t adjustedTotalPts = 0;
    mod.walk([&](jira::EstimateOp op) {
      ++numEstimatesAdjusted;
      adjustedTotalPts += op.getPoints();
    });
    totalPointsRemoved = originalTotalPts - adjustedTotalPts;

    // ── Annotate roadmap promises with per-quarter confidence ─────────────
    mod.walk([&](RoadmapOp op) {
      int64_t quarters = op.getNumQuarters();
      SmallVector<int64_t> conf;
      for (int64_t q = 0; q < quarters; ++q)
        conf.push_back(roadmapConfidence(q));

      OpBuilder b(op);
      op->setAttr("realistic_confidence_per_quarter", b.getDenseI64ArrayAttr(conf));

      auto diag = op.emitRemark() << "sprint-realism: roadmap confidence: ";
      for (int64_t q = 0; q < quarters; ++q)
        diag << "Q" << (q + 1) << "=" << conf[q] << "% ";
      diag << "(beyond Q4: philosophical, not technical)";
    });

    // ── Warn on overcommitted sprints ──────────────────────────────────────
    mod.walk([&](jira::SprintStartOp op) {
      int64_t tickets  = static_cast<int64_t>(op.getTickets().size());
      int64_t capacity = op.getCapacity();
      int64_t load     = tickets * 3; // rough post-realism average
      if (load > capacity)
        op.emitWarning()
            << "sprint-realism: sprint still overcommitted after adjustment ("
            << load << " estimated pts > " << capacity << " capacity) — "
            << "this is fine; it is never fine";
    });

    mod.emitRemark() << "sprint-realism: " << numEstimatesAdjusted
                     << " estimate(s) adjusted, " << totalPointsRemoved
                     << " story points removed from the universe";
  }
};

} // namespace mlir::manager
