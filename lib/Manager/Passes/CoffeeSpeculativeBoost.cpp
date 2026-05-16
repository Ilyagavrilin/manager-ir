//===- CoffeeSpeculativeBoost.cpp - --ffast-coffee Pass -------------------===//
//
// The `--ffast-coffee` optimization pass. Inspired by -ffast-math.
//
// Speculatively inserts worker.caffeinate before every worker.code op, pushing
// workers into the 400–800mg caffeine "danger zone" for maximum throughput.
//
// Trade-offs (mirroring -ffast-math):
//   GAIN:  Worker productivity increases by ~30% in the danger zone.
//   COST:  Bug introduction rate doubles. Workers may enter chaos (≥800mg).
//          team morale may suffer from rant ops.
//
// Like -ffast-math, this pass deliberately violates safety contracts. Unlike
// -ffast-math, the safety contract is "worker mental health", which the
// compiler traditionally ignores.
//
// The pass marks inserted caffeinate ops with {ffast_coffee_induced} so the
// CaffeineToxicityAnalysis can attribute diagnostics correctly.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/IRMapping.h"
#include "mlir/IR/PatternMatch.h"
#include "mlir/Pass/Pass.h"

using namespace mlir;

namespace {

struct CoffeeSpeculativeBoostPass
    : public mlir::manager::impl::CoffeeSpeculativeBoostPassBase<
          CoffeeSpeculativeBoostPass> {

  void runOnOperation() override {
    func::FuncOp func = getOperation();
    MLIRContext *ctx  = func.getContext();

    // Print the required disclaimer. Like -ffast-math's behavior notes.
    func.emitRemark()
        << "☕ --ffast-coffee enabled on '" << func.getName() << "'\n"
           "  Results may include: productivity gains, type errors,\n"
           "  worker.rant emissions, strongly-worded Slack messages,\n"
           "  and a bug count that would make your QA team cry.\n"
           "  Not suitable for production. (Neither is this codebase.)";

    // ── Collect all worker.code ops first (avoid modifying during walk) ──
    SmallVector<worker::CodeOp> codeOps;
    func.walk([&](worker::CodeOp op) { codeOps.push_back(op); });

    if (codeOps.empty()) {
      func.emitRemark("☕ --ffast-coffee: no worker.code ops found — "
                      "either there are no engineers or they are all in meetings");
      return;
    }

    IRRewriter rewriter(ctx);

    for (worker::CodeOp codeOp : codeOps) {
      Value worker    = codeOp.getWorker();
      Location loc    = codeOp.getLoc();
      int64_t boostMg = coffeeBoostMg;

      // ── Check chaos limit if requested ──────────────────────────────────
      if (respectChaosLimit) {
        // Walk the def chain to estimate cumulative caffeine.
        int64_t estimated = 0;
        Value cur = worker;
        while (auto *defOp = cur.getDefiningOp()) {
          if (auto caff = dyn_cast<worker::CaffeinateOp>(defOp)) {
            if (auto *doseOp = caff.getDose().getDefiningOp())
              if (auto dose = dyn_cast<worker::CaffeineDoseOp>(doseOp))
                estimated += dose.getMg();
            cur = caff.getWorker();
          } else {
            break;
          }
        }
        if (estimated + boostMg >= 800) {
          ++numWorkersInducedToChaos;
          codeOp.emitWarning()
              << "☕ --ffast-coffee: skipping caffeination (estimated "
              << estimated + boostMg
              << "mg would exceed chaos threshold and --safe-chaos is set) — "
                 "one small act of mercy from the optimizer";
          continue;
        }
      }

      // ── Insert: worker.caffeine_dose + worker.caffeinate ─────────────────
      rewriter.setInsertionPoint(codeOp);

      // Create the dose value.
      auto doseType = worker::CaffeineType::get(ctx, boostMg);
      auto doseOp = rewriter.create<worker::CaffeineDoseOp>(
          loc,
          /*resultType=*/doseType,
          /*mg=*/rewriter.getI64IntegerAttr(boostMg));

      // Mark as optimizer-induced so CaffeineToxicityAnalysis can distinguish.
      doseOp->setAttr("ffast_coffee_induced", rewriter.getUnitAttr());

      // Determine output type: same HumanType as input.
      auto humanType = worker.getType().cast<worker::HumanType>();

      // Create the caffeinate op.
      auto caffOp = rewriter.create<worker::CaffeinateOp>(
          loc,
          /*resultType=*/humanType,
          /*worker=*/worker,
          /*dose=*/doseOp.getDose());
      caffOp->setAttr("ffast_coffee_induced", rewriter.getUnitAttr());

      // ── Rewire: codeOp's worker operand → caffeinated worker ────────────
      codeOp.getWorkerMutable().assign(caffOp.getEnergizedWorker());

      ++numCaffeinationsInserted;

      // Emit per-insertion note at high verbosity (controlled by no flag here,
      // but useful during debugging).
      codeOp.emitRemark()
          << "☕ --ffast-coffee: injected " << boostMg
          << "mg before worker.code — may your bugs be minor and your "
             "deadlines generous";
    }

    func.emitRemark()
        << "☕ --ffast-coffee summary: " << numCaffeinationsInserted
        << " caffeination(s) inserted, " << numWorkersInducedToChaos
        << " chaos induction(s) "
        << (respectChaosLimit ? "avoided" : "embraced (--safe-chaos was off)");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_COFFEESPECULATIVEBOOSTPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass>
mlir::manager::createCoffeeSpeculativeBoostPass() {
  return std::make_unique<CoffeeSpeculativeBoostPass>();
}
