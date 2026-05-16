//===- CaffeineToxicityAnalysis.cpp - Caffeine Tracking Pass --------------===//
//
// Forward dataflow analysis tracking caffeine (mg) per worker.human value.
//
// Lattice: ⊥=0mg (unknown/safe) → [0,400) safe → [400,800) danger → [800,∞) CHAOS
//
// The pass emits:
//   - note     when a worker enters the safe zone (0–400mg)
//   - warning  when entering the danger zone (400–800mg)
//   - error    when entering chaos (≥800mg)
//
// The --ffast-coffee pass cooperates with this one: it sets a
// "ffast_coffee_induced" attribute on caffeinate ops it inserts, so that
// diagnostics from this pass can distinguish user-written vs. optimizer-injected
// caffeination.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/Value.h"
#include "mlir/Pass/Pass.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/Support/raw_ostream.h"

using namespace mlir;

namespace {

//===----------------------------------------------------------------------===//
// CaffeineState lattice
//===----------------------------------------------------------------------===//

enum class CaffeineZone { Unknown, Safe, Danger, Chaos };

/// The caffeine state for a single worker value: accumulated mg and zone.
struct CaffeineState {
  int64_t totalMg    = 0;
  CaffeineZone zone  = CaffeineZone::Unknown;

  static CaffeineState bottom() { return {0, CaffeineZone::Unknown}; }

  CaffeineState withAdded(int64_t mg, int64_t safeThresh,
                          int64_t chaosThresh) const {
    CaffeineState next;
    next.totalMg = totalMg + mg;
    if (next.totalMg >= chaosThresh)       next.zone = CaffeineZone::Chaos;
    else if (next.totalMg >= safeThresh)   next.zone = CaffeineZone::Danger;
    else                                    next.zone = CaffeineZone::Safe;
    return next;
  }

  bool operator==(const CaffeineState &o) const {
    return totalMg == o.totalMg && zone == o.zone;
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
// The analysis: a forward walk tracking caffeine per worker value
//===----------------------------------------------------------------------===//

struct WorkerCaffeineInfo {
  DenseMap<Value, CaffeineState> states;
  int64_t safeThresh;
  int64_t chaosThresh;

  CaffeineState &get(Value v) {
    if (!states.count(v))
      states[v] = CaffeineState::bottom();
    return states[v];
  }

  /// Process a worker.caffeinate op: add dose mg to the worker's state.
  void processCaffeinate(worker::CaffeinateOp op) {
    Value worker   = op.getWorker();
    Value result   = op.getEnergizedWorker();
    Value doseVal  = op.getDose();

    // Extract the dose magnitude from the defining op.
    int64_t doseMg = 0;
    if (auto *defOp = doseVal.getDefiningOp())
      if (auto doseOp = dyn_cast<worker::CaffeineDoseOp>(defOp))
        doseMg = doseOp.getMg();

    CaffeineState before = get(worker);
    CaffeineState after  = before.withAdded(doseMg, safeThresh, chaosThresh);
    states[result]       = after;
  }

  /// Process threading: if an op takes a worker and returns one (e.g. vacation),
  /// carry the state through.
  void processPassThrough(Value in, Value out) {
    states[out] = get(in);
  }
};

//===----------------------------------------------------------------------===//
// Pass implementation
//===----------------------------------------------------------------------===//

struct CaffeineToxicityAnalysisPass
    : public mlir::manager::impl::CaffeineToxicityAnalysisPassBase<
          CaffeineToxicityAnalysisPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();

    WorkerCaffeineInfo info;
    info.safeThresh  = safeThreshold;
    info.chaosThresh = chaosThreshold;

    // Walk all ops in program order (top-down, left-to-right within blocks).
    mod.walk([&](Operation *op) {
      // ── worker.caffeinate: the core caffeine event ─────────────────────
      if (auto caffOp = dyn_cast<worker::CaffeinateOp>(op)) {
        info.processCaffeinate(caffOp);
        CaffeineState after = info.get(caffOp.getEnergizedWorker());

        bool fromFastCoffee = op->hasAttr("ffast_coffee_induced");
        StringRef suffix = fromFastCoffee
            ? " (speculatively induced by --ffast-coffee; "
              "you were warned about this)"
            : "";

        switch (after.zone) {
        case CaffeineZone::Safe:
          // No diagnostic for safe zone — this is expected behaviour.
          break;

        case CaffeineZone::Danger:
          ++numWorkersInDangerZone;
          op->emitWarning()
              << "caffeine-toxicity: worker enters DANGER ZONE at "
              << after.totalMg << "mg (threshold: " << safeThreshold << "mg)"
              << suffix << "\n"
              << "  productivity: ↑ (fast, unstable)\n"
              << "  bug introduction rate: ↑↑\n"
              << "  this worker may produce commits that 'work on my machine'";
          break;

        case CaffeineZone::Chaos:
          ++numChaosEvents;
          op->emitError()
              << "caffeine-toxicity: CHAOS MODE at " << after.totalMg
              << "mg (chaos threshold: " << chaosThreshold << "mg)" << suffix
              << "\n"
              << "  worker will now emit worker.rant ops uncontrollably\n"
              << "  blast radius: entire team morale\n"
              << "  recommended action: worker.vacation (immediately)\n"
              << "  this is what happens when you enable --ffast-coffee without reading the docs";
          // Insert a synthetic rant annotation so downstream passes know.
          op->setAttr("chaos_caffeine_level",
                      IntegerAttr::get(
                          IntegerType::get(op->getContext(), 64), after.totalMg));
          break;

        case CaffeineZone::Unknown:
          break;
        }
        return;
      }

      // ── worker.vacation: resets caffeine (sleep metabolizes it) ────────
      if (auto vacOp = dyn_cast<worker::VacationOp>(op)) {
        CaffeineState &before = info.get(vacOp.getWorker());
        // Each vacation day metabolizes ~100mg of caffeine.
        int64_t metabolized = vacOp.getDays() * 100;
        CaffeineState after;
        after.totalMg = std::max<int64_t>(0, before.totalMg - metabolized);
        after.zone    = (after.totalMg >= info.chaosThresh)
                            ? CaffeineZone::Chaos
                        : (after.totalMg >= info.safeThresh)
                            ? CaffeineZone::Danger
                            : CaffeineZone::Safe;
        info.states[vacOp.getRestedWorker()] = after;
        if (before.zone == CaffeineZone::Chaos || before.zone == CaffeineZone::Danger)
          op->emitRemark()
              << "caffeine-toxicity: vacation metabolized " << metabolized
              << "mg of caffeine — worker now at " << after.totalMg << "mg ("
              << zoneName(after.zone) << ")";
        return;
      }

      // ── worker.rant: morale damage to peers ────────────────────────────
      if (auto rantOp = dyn_cast<worker::RantOp>(op)) {
        if (!trackRantPropagation)
          return;
        CaffeineState &ranter = info.get(rantOp.getRantingWorker());
        op->emitWarning()
            << "caffeine-toxicity: rant emitted at " << ranter.totalMg << "mg"
            << "\n  blast radius: " << rantOp.getAffectedWorkersCount()
            << " workers\n  message preview: '"
            << rantOp.getMessage().take_front(60) << "...'";
        return;
      }

      // ── Propagate state through ops that thread the worker value ────────
      if (auto caffOp = dyn_cast<worker::CaffeinateOp>(op))
        info.processPassThrough(caffOp.getWorker(), caffOp.getEnergizedWorker());
      else if (auto vacOp = dyn_cast<worker::VacationOp>(op))
        ; // handled above
      else if (auto slackOp = dyn_cast<worker::SlackOp>(op))
        info.processPassThrough(slackOp.getWorker(), slackOp.getSameWorker());
    });

    // ── Summary ──────────────────────────────────────────────────────────
    if (numChaosEvents > 0)
      mod.emitWarning()
          << "caffeine-toxicity summary: " << numChaosEvents
          << " worker(s) entered CHAOS mode — "
             "consider: fewer meetings, more sleep, fewer espressos";
    else if (numWorkersInDangerZone > 0)
      mod.emitRemark()
          << "caffeine-toxicity summary: " << numWorkersInDangerZone
          << " worker(s) in danger zone — fast but fragile";
    else
      mod.emitRemark("caffeine-toxicity summary: all workers within safe "
                     "caffeine limits — healthy, but is anyone even awake?");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_CAFFEINETOXICITYANALYSISPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass>
mlir::manager::createCaffeineToxicityAnalysisPass() {
  return std::make_unique<CaffeineToxicityAnalysisPass>();
}
