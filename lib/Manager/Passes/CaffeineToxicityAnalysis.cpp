//===- CaffeineToxicityAnalysis.cpp - Caffeine Tracking Pass --------------===//
//
// Forward dataflow analysis tracking caffeine (mg) per worker.human value.
//
// Lattice: ⊥=0mg → [0,400) safe → [400,800) danger → [800,∞) CHAOS
//
// Diagnostics:
//   safe     — no note (expected behaviour)
//   danger   — warning (fast but buggy)
//   chaos    — error (rants incoming)
//
// Ops tagged {ffast_coffee_induced} are reported separately so users can
// distinguish their own caffeine from optimizer-injected caffeine.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Operation.h"
#include "mlir/IR/Value.h"
#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

#include "llvm/ADT/DenseMap.h"

using namespace mlir;

namespace mlir::manager {
#define GEN_PASS_DEF_CAFFEINETOXICITYANALYSISPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

namespace mlir::manager {

//===----------------------------------------------------------------------===//
// Caffeine state lattice
//===----------------------------------------------------------------------===//

enum class CaffeineZone { Unknown, Safe, Danger, Chaos };

struct CaffeineState {
  int64_t     totalMg = 0;
  CaffeineZone zone   = CaffeineZone::Unknown;

  static CaffeineState bottom() { return {}; }

  CaffeineState withAdded(int64_t mg, int64_t safeThresh,
                          int64_t chaosThresh) const {
    CaffeineState next;
    next.totalMg = totalMg + mg;
    if (next.totalMg >= chaosThresh)
      next.zone = CaffeineZone::Chaos;
    else if (next.totalMg >= safeThresh)
      next.zone = CaffeineZone::Danger;
    else
      next.zone = CaffeineZone::Safe;
    return next;
  }
};

StringRef zoneName(CaffeineZone z) {
  switch (z) {
  case CaffeineZone::Unknown: return "unknown";
  case CaffeineZone::Safe:    return "safe";
  case CaffeineZone::Danger:  return "DANGER ZONE ☕☕☕";
  case CaffeineZone::Chaos:   return "CHAOS 🔥";
  }
  llvm_unreachable("unknown zone");
}

//===----------------------------------------------------------------------===//
// Per-worker caffeine tracker
//===----------------------------------------------------------------------===//

struct WorkerCaffeineTracker {
  DenseMap<Value, CaffeineState> states;
  int64_t safeThresh;
  int64_t chaosThresh;

  CaffeineState &get(Value v) { return states[v]; }

  void processCaffeinate(worker::CaffeinateOp op) {
    int64_t doseMg = 0;
    if (auto *defOp = op.getDose().getDefiningOp())
      if (auto doseOp = dyn_cast<worker::CaffeineDoseOp>(defOp))
        doseMg = doseOp.getMg();

    CaffeineState after =
        get(op.getWorker()).withAdded(doseMg, safeThresh, chaosThresh);
    states[op.getEnergizedWorker()] = after;
  }

  void processVacation(worker::VacationOp op) {
    int64_t metabolized = op.getDays() * 100;
    CaffeineState &before = get(op.getWorker());
    CaffeineState after;
    after.totalMg = std::max<int64_t>(0, before.totalMg - metabolized);
    after.zone    = (after.totalMg >= chaosThresh)  ? CaffeineZone::Chaos
                    : (after.totalMg >= safeThresh) ? CaffeineZone::Danger
                                                    : CaffeineZone::Safe;
    states[op.getRestedWorker()] = after;
  }
};

//===----------------------------------------------------------------------===//
// Pass
//===----------------------------------------------------------------------===//

struct CaffeineToxicityAnalysisPass
    : public mlir::manager::impl::CaffeineToxicityAnalysisPassBase<
          CaffeineToxicityAnalysisPass> {
  using Base::Base;
  void runOnOperation() override {
    ModuleOp mod = getOperation();

    WorkerCaffeineTracker tracker;
    tracker.safeThresh  = safeThreshold;
    tracker.chaosThresh = chaosThreshold;

    mod.walk([&](Operation *op) {
      if (auto caffOp = dyn_cast<worker::CaffeinateOp>(op)) {
        tracker.processCaffeinate(caffOp);
        CaffeineState after = tracker.get(caffOp.getEnergizedWorker());
        bool fromOptimizer  = op->hasAttr("ffast_coffee_induced");
        StringRef suffix    = fromOptimizer
                                  ? " (injected by --ffast-coffee)"
                                  : "";

        switch (after.zone) {
        case CaffeineZone::Safe:
          break;
        case CaffeineZone::Danger:
          ++numWorkersInDangerZone;
          op->emitWarning()
              << "caffeine-toxicity: DANGER ZONE at " << after.totalMg
              << "mg (threshold: " << safeThreshold << "mg)" << suffix
              << " — productivity ↑, bug rate ↑↑";
          break;
        case CaffeineZone::Chaos:
          ++numChaosEvents;
          op->emitError()
              << "caffeine-toxicity: CHAOS at " << after.totalMg
              << "mg (threshold: " << chaosThreshold << "mg)" << suffix
              << "\n  worker will emit worker.rant ops uncontrollably"
              << "\n  action required: worker.vacation (immediately)";
          op->setAttr("chaos_caffeine_level",
                      IntegerAttr::get(IntegerType::get(op->getContext(), 64),
                                       after.totalMg));
          break;
        case CaffeineZone::Unknown:
          break;
        }
        return;
      }

      if (auto vacOp = dyn_cast<worker::VacationOp>(op)) {
        CaffeineState before = tracker.get(vacOp.getWorker());
        tracker.processVacation(vacOp);
        CaffeineState after = tracker.get(vacOp.getRestedWorker());
        if (before.zone == CaffeineZone::Chaos ||
            before.zone == CaffeineZone::Danger)
          op->emitRemark() << "caffeine-toxicity: vacation metabolized "
                           << (before.totalMg - after.totalMg)
                           << "mg — worker now at " << after.totalMg << "mg ("
                           << zoneName(after.zone) << ")";
        return;
      }

      if (auto rantOp = dyn_cast<worker::RantOp>(op)) {
        if (!trackRantPropagation)
          return;
        CaffeineState &ranter = tracker.get(rantOp.getRantingWorker());
        op->emitWarning()
            << "caffeine-toxicity: rant at " << ranter.totalMg << "mg"
            << " — blast radius: " << rantOp.getAffectedWorkersCount()
            << " workers";
        return;
      }

      if (auto slackOp = dyn_cast<worker::SlackOp>(op))
        tracker.states[slackOp.getSameWorker()] =
            tracker.get(slackOp.getWorker());
    });

    if (numChaosEvents > 0)
      mod.emitWarning() << "caffeine-toxicity: " << numChaosEvents
                        << " chaos event(s) — fewer espressos, more sleep";
    else if (numWorkersInDangerZone > 0)
      mod.emitRemark() << "caffeine-toxicity: " << numWorkersInDangerZone
                       << " worker(s) in danger zone — fast but fragile";
    else
      mod.emitRemark("caffeine-toxicity: all workers within safe limits");
  }
};

} // namespace mlir::manager
