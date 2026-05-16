//===- CoffeeSpeculativeBoost.cpp - --ffast-coffee Pass -------------------===//
//
// Speculatively inserts worker.caffeinate before every worker.code op,
// targeting the 400–800mg caffeine "danger zone" for maximum throughput.
//
// Like -ffast-math: deliberately violates safety contracts (here: worker
// mental health) in exchange for higher output. The disclaimer is mandatory.
//
// Inserted caffeinate ops carry {ffast_coffee_induced} so that the
// CaffeineToxicityAnalysis pass can attribute its diagnostics correctly.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/PatternMatch.h"
#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

using namespace mlir;

namespace mlir::manager {
#define GEN_PASS_DEF_COFFEESPECULATIVEBOOSTPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

namespace mlir::manager {

struct CoffeeSpeculativeBoostPass
    : public mlir::manager::impl::CoffeeSpeculativeBoostPassBase<
          CoffeeSpeculativeBoostPass> {
  using Base::Base;
  void runOnOperation() override {
    func::FuncOp func = getOperation();
    MLIRContext *ctx  = func.getContext();

    func.emitRemark()
        << "☕ --ffast-coffee enabled on '" << func.getName() << "'\n"
           "  Results may include productivity gains, type errors,\n"
           "  worker.rant emissions, and strongly-worded Slack messages.\n"
           "  Not suitable for production. (Neither is this codebase.)";

    SmallVector<worker::CodeOp> codeOps;
    func.walk([&](worker::CodeOp op) { codeOps.push_back(op); });

    if (codeOps.empty()) {
      func.emitRemark("☕ --ffast-coffee: no worker.code ops — "
                      "no engineers, or they're all in meetings");
      return;
    }

    IRRewriter rewriter(ctx);

    for (worker::CodeOp codeOp : codeOps) {
      Value    worker  = codeOp.getWorker();
      Location loc     = codeOp.getLoc();
      int64_t  boostMg = coffeeBoostMg;

      // Optionally skip if adding this dose would push past the chaos limit.
      if (respectChaosLimit) {
        int64_t estimated = 0;
        Value cur = worker;
        while (auto *defOp = cur.getDefiningOp()) {
          if (auto c = dyn_cast<worker::CaffeinateOp>(defOp)) {
            if (auto *d = c.getDose().getDefiningOp())
              if (auto dose = dyn_cast<worker::CaffeineDoseOp>(d))
                estimated += dose.getMg();
            cur = c.getWorker();
          } else {
            break;
          }
        }
        if (estimated + boostMg >= 800) {
          ++numWorkersInducedToChaos;
          codeOp.emitRemark()
              << "☕ --ffast-coffee: skipping — "
              << estimated + boostMg
              << "mg would exceed chaos threshold; --safe-chaos is set";
          continue;
        }
      }

      rewriter.setInsertionPoint(codeOp);

      auto doseType = worker::CaffeineType::get(ctx, boostMg);
      auto doseOp   = rewriter.create<worker::CaffeineDoseOp>(
          loc, doseType, rewriter.getI64IntegerAttr(boostMg));
      doseOp->setAttr("ffast_coffee_induced", rewriter.getUnitAttr());

      auto humanType = worker.getType().cast<worker::HumanType>();
      auto caffOp    = rewriter.create<worker::CaffeinateOp>(
          loc, humanType, worker, doseOp.getDose());
      caffOp->setAttr("ffast_coffee_induced", rewriter.getUnitAttr());

      codeOp.getWorkerMutable().assign(caffOp.getEnergizedWorker());
      ++numCaffeinationsInserted;
    }

    func.emitRemark()
        << "☕ --ffast-coffee: " << numCaffeinationsInserted
        << " injection(s), " << numWorkersInducedToChaos
        << " chaos induction(s) "
        << (respectChaosLimit ? "avoided" : "unleashed");
  }
};

} // namespace mlir::manager
