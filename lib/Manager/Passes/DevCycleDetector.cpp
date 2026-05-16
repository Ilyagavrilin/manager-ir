//===- DevCycleDetector.cpp - Development Cycle Detection Pass ------------===//
//
// Detects DevCycles™: closed loops of code → test → bug → ticket → debug
// that result in engineers working indefinitely without shipping anything.
//
// Algorithm: build a semantic dependency graph over the ops, then find SCCs
// using a manual implementation of Tarjan's algorithm. An SCC of size > 1 is
// a cycle. SCCs involving jira.reopen_ticket are flagged as zombie cycles.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"
#include "Manager/ManagerDialect.h"
#include "Jira/JiraDialect.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Operation.h"
#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SmallVector.h"

using namespace mlir;

// Base class template must be visible before the pass struct is defined.
namespace mlir::manager {
#define GEN_PASS_DEF_DEVCYCLEDETECTORPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

//===----------------------------------------------------------------------===//
// Semantic dependency graph
//
// In SSA form, use-def chains are acyclic by construction. The DevCycle™
// exists at the *semantic* level: the output of worker.debug feeds back into
// worker.code, which feeds into worker.test, which feeds jira ops, which
// eventually re-assign work to the same worker. We model this by building an
// explicit directed graph via SSA edges plus one extra semantic back-edge:
// jira.reopen_ticket → the earliest jira.create_ticket in the same block.
//
//===----------------------------------------------------------------------===//

namespace mlir::manager {

struct DepNode {
  Operation *op;
  SmallVector<Operation *, 4> successors;
};

/// Populate `targets` with the semantic successors of `from`.
/// Uses SSA def-use edges plus the reopen→create back-edge.
void getSemanticEdges(Operation *from, SmallVectorImpl<Operation *> &targets) {
  for (Value result : from->getResults())
    for (Operation *user : result.getUsers())
      targets.push_back(user);

  // Extra back-edge: reopen_ticket → create_ticket closes the zombie cycle.
  if (isa<jira::ReopenTicketOp>(from)) {
    Block *block = from->getBlock();
    for (Operation &op : *block) {
      if (isa<jira::CreateTicketOp>(&op)) {
        targets.push_back(&op);
        break;
      }
    }
  }
}

struct SemanticGraph {
  DenseMap<Operation *, unsigned> opToIndex;
  SmallVector<DepNode> nodes;

  void build(ModuleOp mod) {
    mod.walk([&](Operation *op) {
      opToIndex[op] = nodes.size();
      nodes.push_back({op, {}});
    });
    for (auto &node : nodes) {
      SmallVector<Operation *, 4> targets;
      getSemanticEdges(node.op, targets);
      for (Operation *t : targets)
        if (opToIndex.count(t))
          node.successors.push_back(t);
    }
  }
};

//===----------------------------------------------------------------------===//
// Tarjan's SCC — iterative-friendly recursive implementation
//===----------------------------------------------------------------------===//

struct TarjanSCC {
  DenseMap<Operation *, int>  index;
  DenseMap<Operation *, int>  lowlink;
  DenseMap<Operation *, bool> onStack;
  SmallVector<Operation *>    stack;
  int nextIndex = 0;

  SmallVector<SmallVector<Operation *>> sccs;

  void run(SemanticGraph &graph) {
    for (auto &node : graph.nodes)
      if (!index.count(node.op))
        strongconnect(node, graph);
  }

  void strongconnect(DepNode &v, SemanticGraph &graph) {
    index[v.op] = lowlink[v.op] = nextIndex++;
    stack.push_back(v.op);
    onStack[v.op] = true;

    for (Operation *wOp : v.successors) {
      if (!index.count(wOp)) {
        strongconnect(graph.nodes[graph.opToIndex[wOp]], graph);
        lowlink[v.op] = std::min(lowlink[v.op], lowlink[wOp]);
      } else if (onStack.lookup(wOp)) {
        lowlink[v.op] = std::min(lowlink[v.op], index[wOp]);
      }
    }

    if (lowlink[v.op] == index[v.op]) {
      SmallVector<Operation *> scc;
      Operation *w;
      do {
        w = stack.pop_back_val();
        onStack[w] = false;
        scc.push_back(w);
      } while (w != v.op);
      sccs.push_back(std::move(scc));
    }
  }
};

//===----------------------------------------------------------------------===//
// Cycle classification and diagnostics
//===----------------------------------------------------------------------===//

enum class CycleKind { BugFix, ReviewLoop, ZombieLoop, MeetingVortex, Unknown };

CycleKind classifyCycle(ArrayRef<Operation *> scc) {
  bool hasCode = false, hasDebug = false, hasBug = false;
  bool hasTicket = false, hasReopen = false, hasReview = false;
  bool hasMeeting = false;

  for (Operation *op : scc) {
    hasCode    |= isa<worker::CodeOp>(op);
    hasDebug   |= isa<worker::DebugOp>(op);
    hasBug     |= isa<worker::ExtractBugOp>(op);
    hasTicket  |= isa<jira::CreateTicketOp>(op);
    hasReopen  |= isa<jira::ReopenTicketOp>(op);
    hasReview  |= isa<worker::CodeReviewOp>(op);
    hasMeeting |= op->getName().getStringRef() == "manager.meeting";
  }

  if (hasReopen)                                   return CycleKind::ZombieLoop;
  if (hasCode && hasDebug && hasBug && hasTicket)  return CycleKind::BugFix;
  if (hasCode && hasReview)                        return CycleKind::ReviewLoop;
  if (hasMeeting)                                  return CycleKind::MeetingVortex;
  return CycleKind::Unknown;
}

StringRef describeCycle(CycleKind kind) {
  switch (kind) {
  case CycleKind::BugFix:
    return "DevCycle™ — engineer trapped in eternal bug-fix loop: "
           "code → test → bug → ticket → debug → (repeat until retirement)";
  case CycleKind::ReviewLoop:
    return "ReviewCycle™ — code perpetually rejected in code review: "
           "code → review (rejected) → rework → (repeat)";
  case CycleKind::ZombieLoop:
    return "ZombieCycle™ — ticket refuses to die: "
           "close_ticket → reopen_ticket → ... (∞)";
  case CycleKind::MeetingVortex:
    return "MeetingVortex™ — meeting spawns follow-up meeting: "
           "this team is no longer engineering; they are professional attendees";
  case CycleKind::Unknown:
    return "UnknownCycle™ — cycle detected; nature unclear; consider vacation";
  }
  llvm_unreachable("unhandled cycle kind");
}

//===----------------------------------------------------------------------===//
// Pass
//===----------------------------------------------------------------------===//

struct DevCycleDetectorPass
    : public mlir::manager::impl::DevCycleDetectorPassBase<DevCycleDetectorPass> {
  using Base::Base;
  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    SemanticGraph graph;
    graph.build(mod);

    TarjanSCC tarjan;
    tarjan.run(graph);

    int cycleId = 0;
    for (auto &scc : tarjan.sccs) {
      if (scc.size() <= 1)
        continue;

      ++numCyclesFound;
      ++cycleId;

      CycleKind kind  = classifyCycle(scc);
      int64_t length  = static_cast<int64_t>(scc.size());

      for (Operation *op : scc)
        if (isa<jira::ReopenTicketOp>(op))
          ++numZombieTickets;

      Operation *anchor = scc.front();
      auto diag = (length > maxCycleLength) ? anchor->emitError()
                                            : anchor->emitWarning();
      diag << "[DevCycle #" << cycleId << "] " << describeCycle(kind) << "\n"
           << "  cycle length : " << length << " ops\n"
           << "  escape time  : "
           << (kind == CycleKind::ZombieLoop
                   ? "never (the ticket is immortal)"
               : length > 10
                   ? "unknown — suffering beyond measurement"
                   : "2–4 sprints, optimistically")
           << "\n  suggestion   : worker.vacation";

      if (annotate) {
        auto idAttr = IntegerAttr::get(IntegerType::get(ctx, 64), cycleId);
        for (Operation *op : scc)
          op->setAttr("dev_cycle_id", idAttr);
      }

      if (!suppressPivotNotes) {
        int pivots = 0;
        mod.walk([&](PivotOp) { ++pivots; });
        if (pivots >= 3)
          anchor->emitRemark()
              << "pivot note: " << pivots << " strategy pivots in this module — "
                 "pivots do not break DevCycles™; they just rebrand them";
      }
    }

    if (numCyclesFound == 0)
      mod.emitRemark("dev-cycle-detect: no DevCycles™ found — "
                     "either your processes are healthy or this pass is broken");
  }
};

} // namespace mlir::manager
