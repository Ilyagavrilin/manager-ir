//===- BurnoutPrevention.cpp - Burnout Prevention Pass --------------------===//
//
// Morale liveness analysis + vacation insertion.
//
// Algorithm:
//   1. Walk all operations and assign morale deltas based on op type.
//   2. Track cumulative morale per worker value in program order.
//   3. When cumulative morale drops below `burnoutThreshold`, insert a
//      worker.vacation op at the next safe insertion point (not in a sprint).
//   4. Rewire uses of the worker value after the vacation point to use the
//      rested worker value.
//
// Morale model (per op):
//   worker.code:        -2   (coding drains you, but it's the job)
//   worker.debug:       -3   (debugging is worse; you're fixing your own mistakes)
//   worker.code_review: -1   (approving) / -2 (rejecting)
//   manager.meeting:    -3   (per meeting, per attendee)
//   worker.caffeinate:   0   (caffeine != happiness)
//   worker.slack:       +1   (Slack time is slightly restorative — debatable)
//   worker.vacation:   +15   (finally)
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/Dominance.h"
#include "mlir/IR/IRMapping.h"
#include "mlir/Pass/Pass.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SetVector.h"

using namespace mlir;

namespace {

//===----------------------------------------------------------------------===//
// Morale delta table
//===----------------------------------------------------------------------===//

static int64_t getMoraleDelta(Operation *op) {
  if (isa<worker::CodeOp>(op))          return -2;
  if (isa<worker::DebugOp>(op))         return -3;
  if (isa<worker::CodeReviewOp>(op))    return -2; // approximate; reject/approve varies
  if (isa<worker::SlackOp>(op))         return +1;
  if (isa<worker::VacationOp>(op))      return +15;
  if (isa<worker::CaffeinateOp>(op))    return 0;
  if (isa<worker::RantOp>(op))          return -5; // being the ranter is demoralizing too
  if (op->getName().getStringRef() == "manager.meeting") return -3;
  return 0; // other ops: neutral
}

//===----------------------------------------------------------------------===//
// WorkerMoraleTracker
//===----------------------------------------------------------------------===//

/// Tracks the cumulative morale for a worker value as ops that use it execute.
struct WorkerMoraleTracker {
  struct WorkerState {
    int64_t morale = 100; // full morale on hire
    SmallVector<Operation *> drainingOps; // ops that reduced morale
  };

  DenseMap<Value, WorkerState> states;
  int64_t burnoutThreshold;
  int64_t vacationDays;

  void track(Value workerVal) {
    if (!states.count(workerVal))
      states[workerVal] = WorkerState{};
  }

  /// Process an op that uses a worker value. Returns true if morale dropped
  /// below threshold after this op.
  bool process(Value workerVal, Operation *op) {
    track(workerVal);
    WorkerState &state = states[workerVal];
    int64_t delta = getMoraleDelta(op);
    if (delta != 0) {
      state.morale += delta;
      if (delta < 0)
        state.drainingOps.push_back(op);
    }
    return state.morale <= burnoutThreshold;
  }

  int64_t getMorale(Value v) {
    if (!states.count(v)) return 100;
    return states[v].morale;
  }
};

//===----------------------------------------------------------------------===//
// Pass implementation
//===----------------------------------------------------------------------===//

struct BurnoutPreventionPass
    : public mlir::manager::impl::BurnoutPreventionPassBase<
          BurnoutPreventionPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    WorkerMoraleTracker tracker;
    tracker.burnoutThreshold = burnoutThreshold;
    tracker.vacationDays     = vacationDays;

    // ── Phase 1: Walk and identify at-risk workers ───────────────────────
    // We collect (worker_value, insertion_point_op) pairs for vacation insertion.
    struct VacationSite {
      Value workerBefore;    // the worker value before vacation
      Operation *insertBefore; // insert worker.vacation before this op
      int64_t moraleAtSite;
    };
    SmallVector<VacationSite> sites;

    mod.walk([&](Operation *op) {
      // Track morale for all worker.human operands.
      for (Value operand : op->getOperands()) {
        if (!operand.getType().isa<worker::HumanType>())
          continue;

        bool belowThreshold = tracker.process(operand, op);
        if (!belowThreshold)
          continue;

        // Found a risk site. Check we're not inside a sprint (vacation
        // inside sprints is invalid per VacationOp verifier).
        bool inSprint = false;
        Operation *parent = op->getParentOp();
        while (parent) {
          if (parent->getName().getStringRef() == "manager.sprint") {
            inSprint = true;
            break;
          }
          parent = parent->getParentOp();
        }

        if (inSprint) {
          op->emitWarning()
              << "burnout-prevention: worker morale critically low ("
              << tracker.getMorale(operand)
              << ") inside a sprint region — "
                 "cannot insert vacation mid-sprint; "
                 "worker will persevere (i.e., suffer) until sprint end";
          continue;
        }

        // Don't insert multiple vacations for the same worker value.
        bool alreadyScheduled = llvm::any_of(
            sites, [&](const VacationSite &s) { return s.workerBefore == operand; });
        if (alreadyScheduled)
          continue;

        sites.push_back({operand, op, tracker.getMorale(operand)});
      }
    });

    // ── Phase 2: Insert vacation ops ────────────────────────────────────
    OpBuilder builder(ctx);

    for (auto &site : sites) {
      Value worker       = site.workerBefore;
      Operation *anchor  = site.insertBefore;
      int64_t morale     = site.moraleAtSite;

      builder.setInsertionPoint(anchor);
      Location loc = worker.getLoc();

      // Create vacation op.
      auto vacOp = builder.create<worker::VacationOp>(
          loc,
          /*resultType=*/worker.getType(),
          /*worker=*/worker,
          /*days=*/builder.getI64IntegerAttr(vacationDays));
      vacOp->setAttr("burnout_prevention_inserted", builder.getUnitAttr());

      Value restedWorker = vacOp.getRestedWorker();

      // Replace all uses of `worker` that come AFTER the vacation insertion
      // point with the rested worker value.
      // We can't use replaceAllUsesWith because we only want forward uses.
      // Instead, walk through uses and replace those dominated by the vacation.
      SmallVector<OpOperand *> usesToReplace;
      for (OpOperand &use : worker.getUses()) {
        Operation *user = use.getOwner();
        // Only replace uses that come after the vacation op.
        if (user == vacOp.getOperation())
          continue;
        // Heuristic: same block, after the vacation op.
        if (user->getBlock() == vacOp->getBlock() &&
            vacOp->isBeforeInBlock(user))
          usesToReplace.push_back(&use);
      }
      for (OpOperand *use : usesToReplace)
        use->set(restedWorker);

      ++numVacationsInserted;
      ++numBurnoutsAvoided;

      anchor->emitRemark()
          << "burnout-prevention: inserted worker.vacation(" << vacationDays
          << " days) — worker morale was " << morale
          << " (threshold: " << burnoutThreshold << "); "
          << "worker restored; productivity will resume after vacation";
    }

    // ── Summary ───────────────────────────────────────────────────────────
    if (numVacationsInserted > 0)
      mod.emitRemark()
          << "burnout-prevention: inserted " << numVacationsInserted
          << " vacation(s), preventing " << numBurnoutsAvoided
          << " potential burnout(s) — "
             "your engineers will return refreshed and slightly less bitter";
    else
      mod.emitRemark(
          "burnout-prevention: no interventions required — "
          "either morale is healthy or this module has no engineers "
          "(also possible: they all burned out before the pass ran)");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_BURNOUTPREVENTIONPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass> mlir::manager::createBurnoutPreventionPass() {
  return std::make_unique<BurnoutPreventionPass>();
}
