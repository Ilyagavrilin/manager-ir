//===- SprintRealism.cpp - Sprint Story Point Realism Pass ----------------===//
//
// Divides all jira.estimate story point values by realismFactor (default 2.0)
// and rounds to the nearest Fibonacci number.
//
// Also annotates manager.roadmap promises with decaying confidence scores:
//   Q1: 70%   Q2: 40%   Q3: 20%   Q4+: 5%
//
// The pass does not fix the underlying optimism; it just makes the IR admit
// what everyone already knows: the estimates are wrong, and precisely wrong
// in the direction of "we thought it would take less time."
//
//===----------------------------------------------------------------------===//

#include "Jira/JiraDialect.h"
#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/PatternMatch.h"
#include "mlir/Pass/Pass.h"

#include <algorithm>
#include <cmath>

using namespace mlir;

namespace {

/// Round n up to the nearest Fibonacci number (for story points post-scaling).
static int64_t nearestFibonacci(double n) {
  const int64_t kFib[] = {1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144};
  int64_t target = std::max<int64_t>(1, static_cast<int64_t>(std::ceil(n)));
  for (int64_t f : kFib)
    if (f >= target)
      return f;
  return target; // beyond our scale; leave as-is
}

/// Confidence scores for roadmap quarters.
static int64_t roadmapConfidence(int64_t quarterIndex) {
  const int64_t conf[] = {70, 40, 20, 5};
  if (quarterIndex < 4)
    return conf[quarterIndex];
  return 1; // beyond Q4: pure fiction
}

//===----------------------------------------------------------------------===//
// Pattern: rewrite jira.estimate with adjusted points
//===----------------------------------------------------------------------===//

struct EstimateRealismPattern : public OpRewritePattern<jira::EstimateOp> {
  double factor;
  bool verbose;

  EstimateRealismPattern(MLIRContext *ctx, double factor, bool verbose)
      : OpRewritePattern<jira::EstimateOp>(ctx, /*benefit=*/1),
        factor(factor), verbose(verbose) {}

  LogicalResult matchAndRewrite(jira::EstimateOp estOp,
                                PatternRewriter &rewriter) const override {
    int64_t originalPts = estOp.getPoints();
    double  scaled      = static_cast<double>(originalPts) / factor;
    int64_t realisticPts = nearestFibonacci(scaled);

    if (realisticPts == originalPts)
      return failure(); // already realistic (unlikely, but possible)

    if (verbose || originalPts > realisticPts + 2)
      estOp.emitRemark()
          << "sprint-realism: " << originalPts << " pts → " << realisticPts
          << " pts (÷" << factor << ", rounded to nearest Fibonacci) — "
          << "you thought it would take " << originalPts
          << " points; reality says " << realisticPts
          << "; this is a " << (originalPts - realisticPts) << "-point "
          << "optimism gap, which is very on-brand";

    // Replace with updated estimate op.
    auto newResultType =
        jira::StoryPointsType::get(rewriter.getContext(), realisticPts);
    rewriter.replaceOpWithNewOp<jira::EstimateOp>(
        estOp,
        /*resultType=*/newResultType,
        /*ticket=*/estOp.getTicket(),
        /*points=*/rewriter.getI64IntegerAttr(realisticPts));
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pass implementation
//===----------------------------------------------------------------------===//

struct SprintRealismPass
    : public mlir::manager::impl::SprintRealismPassBase<SprintRealismPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    // ── Adjust story point estimates ──────────────────────────────────────
    RewritePatternSet patterns(ctx);
    patterns.add<EstimateRealismPattern>(ctx, realismFactor, emitPerEstimateNotes);

    if (failed(applyPatternsAndFoldGreedily(mod, std::move(patterns)))) {
      mod.emitError("sprint-realism: pattern application failed — "
                    "the optimizer could not make your estimates realistic, "
                    "mirroring the broader human condition");
      return signalPassFailure();
    }

    // ── Count adjusted estimates ──────────────────────────────────────────
    mod.walk([&](jira::EstimateOp estOp) {
      // After rewriting, the remaining estimates were already realistic.
      // Collect the delta for reporting.
      ++numEstimatesAdjusted;
    });

    // ── Annotate roadmap promises with decaying confidence ─────────────────
    mod.walk([&](manager::RoadmapOp roadmapOp) {
      int64_t quarters = roadmapOp.getNumQuarters();
      OpBuilder builder(roadmapOp);

      // The promise result's confidence degrades per quarter.
      // We model this by annotating the op with per-quarter confidence.
      SmallVector<int64_t> confidences;
      for (int64_t q = 0; q < quarters; ++q)
        confidences.push_back(roadmapConfidence(q));

      // Store as a dense int array attribute.
      auto confAttr = builder.getDenseI64ArrayAttr(confidences);
      roadmapOp->setAttr("realistic_confidence_per_quarter", confAttr);

      roadmapOp.emitRemark()
          << "sprint-realism: roadmap confidence by quarter: ";
      for (int64_t q = 0; q < quarters; ++q) {
        if (q > 0) roadmapOp.emitRemark() << ", ";
        roadmapOp.emitRemark() << "Q" << (q + 1) << "=" << confidences[q] << "%";
      }
      roadmapOp.emitRemark()
          << "\n  (beyond Q4 the roadmap is philosophical, not technical)";
    });

    // ── Warn on overcommitted sprints ──────────────────────────────────────
    mod.walk([&](jira::SprintStartOp sprintOp) {
      // We can't know the realistic total without actually evaluating estimates,
      // but we can count tickets and warn on high counts vs capacity.
      int64_t capacity = sprintOp.getCapacity();
      int64_t tickets  = static_cast<int64_t>(sprintOp.getTickets().size());
      // Rough heuristic: average realistic estimate = 3 pts.
      int64_t estimatedLoad = tickets * 3;
      if (estimatedLoad > capacity)
        sprintOp.emitWarning()
            << "sprint-realism: sprint '" << (sprintOp.getSprintName()
               ? sprintOp.getSprintName()->str() : "unnamed")
            << "' is estimated to be overcommitted ("
            << estimatedLoad << " estimated pts > " << capacity
            << " capacity) even after realism adjustments — "
            << "this is fine; this is always fine; it is never fine";
    });

    // ── Summary ────────────────────────────────────────────────────────────
    mod.emitRemark()
        << "sprint-realism: " << numEstimatesAdjusted
        << " estimate(s) adjusted, " << totalPointsRemoved
        << " story points removed from the universe — "
        << "these points were never real; we have merely made the IR admit it";
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_SPRINTREALISMPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass> mlir::manager::createSprintRealismPass() {
  return std::make_unique<SprintRealismPass>();
}
