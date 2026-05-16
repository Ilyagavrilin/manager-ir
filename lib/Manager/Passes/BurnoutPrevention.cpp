//===- BurnoutPrevention.cpp - Burnout Prevention Pass --------------------===//
//
// Morale liveness analysis + vacation insertion.
//
// Morale delta model:
//   worker.code        -2   worker.debug       -3
//   worker.code_review -2   worker.rant        -5
//   worker.slack       +1   worker.vacation   +15
//   manager.meeting    -3   all others          0
//
// Walk order: the pass accumulates morale drain for each worker.human Value.
// When the running total drops to or below `burnoutThreshold`, a
// worker.vacation is inserted before the triggering op (if not inside a
// manager.sprint region). Forward uses of the worker value after that point
// are rewired to the rested worker value.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"

using namespace mlir;

namespace mlir::manager {
#define GEN_PASS_DEF_BURNOUTPREVENTIONPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

namespace mlir::manager {

static int64_t getMoraleDelta(Operation *op) {
  if (isa<worker::CodeOp>(op))        return -2;
  if (isa<worker::DebugOp>(op))       return -3;
  if (isa<worker::CodeReviewOp>(op))  return -2;
  if (isa<worker::SlackOp>(op))       return +1;
  if (isa<worker::VacationOp>(op))    return +15;
  if (isa<worker::RantOp>(op))        return -5;
  if (op->getName().getStringRef() == "manager.meeting") return -3;
  return 0;
}

static bool insideSprint(Operation *op) {
  for (Operation *p = op->getParentOp(); p; p = p->getParentOp())
    if (p->getName().getStringRef() == "manager.sprint")
      return true;
  return false;
}

struct BurnoutPreventionPass
    : public mlir::manager::impl::BurnoutPreventionPassBase<
          BurnoutPreventionPass> {
  using Base::Base;
  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    // morale[v] = current morale of the worker value v.
    DenseMap<Value, int64_t> morale;

    auto getOrInit = [&](Value v) -> int64_t & {
      auto [it, inserted] = morale.try_emplace(v, 100LL);
      return it->second;
    };

    // Collect sites where a vacation should be inserted:
    // (workerValue, opThatTriggered, moraleAtTrigger).
    struct VacationSite {
      Value     worker;
      Operation *insertBefore;
      int64_t   moraleAtSite;
    };
    SmallVector<VacationSite> sites;
    DenseSet<Value>           alreadyScheduled;

    mod.walk([&](Operation *op) {
      int64_t delta = getMoraleDelta(op);
      if (delta == 0)
        return;

      for (Value operand : op->getOperands()) {
        if (!operand.getType().isa<worker::HumanType>())
          continue;

        int64_t &m = getOrInit(operand);
        m += delta;

        if (m > burnoutThreshold)
          continue;
        if (alreadyScheduled.count(operand))
          continue;
        if (insideSprint(op)) {
          op->emitWarning()
              << "burnout-prevention: worker morale critically low (" << m
              << ") inside a sprint — "
                 "cannot insert vacation mid-sprint; worker will persevere";
          continue;
        }
        sites.push_back({operand, op, m});
        alreadyScheduled.insert(operand);
      }
    });

    // Insert vacations and rewire forward uses.
    OpBuilder builder(ctx);
    for (auto &site : sites) {
      builder.setInsertionPoint(site.insertBefore);
      Location loc = site.worker.getLoc();

      auto vacOp = builder.create<worker::VacationOp>(
          loc, site.worker.getType(), site.worker,
          builder.getI64IntegerAttr(vacationDays));
      vacOp->setAttr("burnout_prevention_inserted", builder.getUnitAttr());

      Value rested = vacOp.getRestedWorker();

      // Rewire uses of the original worker value that appear after the vacation.
      SmallVector<OpOperand *> toReplace;
      for (OpOperand &use : site.worker.getUses()) {
        Operation *user = use.getOwner();
        if (user == vacOp.getOperation())
          continue;
        if (user->getBlock() == vacOp->getBlock() &&
            vacOp->isBeforeInBlock(user))
          toReplace.push_back(&use);
      }
      for (OpOperand *use : toReplace)
        use->set(rested);

      ++numVacationsInserted;
      ++numBurnoutsAvoided;

      site.insertBefore->emitRemark()
          << "burnout-prevention: inserted vacation(" << vacationDays
          << " days) — morale was " << site.moraleAtSite
          << " (threshold: " << burnoutThreshold << ")";
    }

    if (numVacationsInserted > 0)
      mod.emitRemark() << "burnout-prevention: " << numVacationsInserted
                       << " vacation(s) inserted, " << numBurnoutsAvoided
                       << " burnout(s) prevented";
    else
      mod.emitRemark("burnout-prevention: no interventions required — "
                     "morale is healthy (or there are no workers)");
  }
};

} // namespace mlir::manager
