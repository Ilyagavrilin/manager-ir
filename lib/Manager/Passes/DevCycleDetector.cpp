//===- DevCycleDetector.cpp - Development Cycle Detection Pass ------------===//
//
// Detects DevCycles™: closed loops of code → test → bug → ticket → debug
// that result in engineers working indefinitely without shipping anything.
//
// Algorithm: build a semantic dependency graph over the ops, then find SCCs
// using Tarjan's algorithm (via llvm::scc_iterator). An SCC of size > 1 is
// a cycle. SCCs involving jira.reopen_ticket are flagged as zombie cycles.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"
#include "Jira/JiraDialect.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/Diagnostics.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/Visitors.h"
#include "mlir/Pass/Pass.h"

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SCCIterator.h"
#include "llvm/ADT/SetVector.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/GraphTraits.h"

using namespace mlir;

//===----------------------------------------------------------------------===//
// Semantic dependency graph
//
// In SSA form, use-def chains are acyclic by construction. The DevCycle™
// exists at the *semantic* level: the output of a worker.debug feeds into a
// worker.code, which feeds into worker.test, which feeds into jira ops, which
// eventually re-assign work to the same worker. We model this by building an
// explicit directed graph from op to op via these semantic edges.
//
//===----------------------------------------------------------------------===//

namespace {

/// A node in the semantic dependency graph. Wraps an MLIR Operation*.
struct DepNode {
  Operation *op;
  SmallVector<Operation *, 4> successors; // semantic edges to downstream ops
};

/// Assigns "edge types" between op kinds — the semantic flow of the DevCycle.
/// Returns true and populates `targets` if `from` has semantic edges to ops
/// that use its results in the characteristic DevCycle pattern.
bool getSemanticEdges(Operation *from, SmallVectorImpl<Operation *> &targets) {
  bool added = false;

  // Every result user is a semantic successor.
  for (Value result : from->getResults()) {
    for (Operation *user : result.getUsers()) {
      targets.push_back(user);
      added = true;
    }
  }

  // Extra semantic edge: jira.reopen_ticket → the op that originally
  // created the now-closed ticket. This closes the cycle conceptually.
  if (isa<jira::ReopenTicketOp>(from)) {
    // The closed ticket came from a jira.close_ticket somewhere upstream.
    // We add an edge back to the original create_ticket in the same block
    // to model the cycle closing. In practice, walk the parent block.
    Block *block = from->getBlock();
    for (Operation &op : *block) {
      if (isa<jira::CreateTicketOp>(&op)) {
        targets.push_back(&op);
        added = true;
        break;
      }
    }
  }
  return added;
}

/// The full semantic graph over all ops in a module.
struct SemanticGraph {
  // Maps op pointer → index in `nodes`
  DenseMap<Operation *, unsigned> opToIndex;
  SmallVector<DepNode> nodes;

  void build(ModuleOp mod) {
    // First pass: assign indices to all ops.
    mod.walk([&](Operation *op) {
      opToIndex[op] = nodes.size();
      nodes.push_back({op, {}});
    });

    // Second pass: fill in semantic edges.
    for (auto &node : nodes) {
      SmallVector<Operation *, 4> targets;
      getSemanticEdges(node.op, targets);
      for (Operation *t : targets)
        if (opToIndex.count(t))
          node.successors.push_back(t);
    }
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// GraphTraits for llvm::scc_iterator over SemanticGraph nodes
//===----------------------------------------------------------------------===//

namespace llvm {

template <>
struct GraphTraits<DepNode *> {
  using NodeRef = DepNode *;
  using ChildIteratorType = SmallVectorImpl<Operation *>::iterator;

  static NodeRef getEntryNode(DepNode *n) { return n; }
  static ChildIteratorType child_begin(DepNode *n) {
    return n->successors.begin();
  }
  static ChildIteratorType child_end(DepNode *n) {
    return n->successors.end();
  }
};

// We can't scc_iterator over DepNode* directly because the child iterator
// returns Operation*, not DepNode*. We'll do Tarjan manually below.

} // namespace llvm

//===----------------------------------------------------------------------===//
// Tarjan's SCC — manual implementation for our mixed-type graph
//===----------------------------------------------------------------------===//

namespace {

struct TarjanSCC {
  DenseMap<Operation *, int> index;
  DenseMap<Operation *, int> lowlink;
  DenseMap<Operation *, bool> onStack;
  SmallVector<Operation *> stack;
  int nextIndex = 0;

  // Result: list of SCCs, each SCC is a list of ops.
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

    // If v is a root node, pop the SCC.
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
// Pass implementation
//===----------------------------------------------------------------------===//

/// Classify the semantic "type" of a cycle for nicer diagnostics.
enum class CycleKind {
  BugFix,     // code → test → bug → ticket → debug → code
  ReviewLoop, // code → review (rejected) → code
  ZombieLoop, // create_ticket → close → reopen → (repeat)
  Meeting,    // meeting → meeting → meeting (meetings beget meetings)
  Unknown,
};

CycleKind classifyCycle(ArrayRef<Operation *> scc) {
  bool hasCode   = false, hasDebug  = false, hasBug  = false;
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

  if (hasReopen)               return CycleKind::ZombieLoop;
  if (hasCode && hasDebug && hasBug && hasTicket) return CycleKind::BugFix;
  if (hasCode && hasReview)    return CycleKind::ReviewLoop;
  if (hasMeeting)              return CycleKind::Meeting;
  return CycleKind::Unknown;
}

StringRef describeCycle(CycleKind kind) {
  switch (kind) {
  case CycleKind::BugFix:
    return "DevCycle™ — engineer trapped in eternal bug-fix loop: "
           "code → test → bug → ticket → debug → (repeat until retirement)";
  case CycleKind::ReviewLoop:
    return "ReviewCycle™ — code perpetually rejected in code review: "
           "code → review (rejected) → rework → review (rejected) → ...";
  case CycleKind::ZombieLoop:
    return "ZombieCycle™ — ticket refuses to die: "
           "close_ticket → reopen_ticket → close_ticket → ... (∞)";
  case CycleKind::Meeting:
    return "MeetingVortex™ — meeting spawns follow-up meeting spawns follow-up: "
           "this team is no longer engineering, they are professional attendees";
  case CycleKind::Unknown:
    return "UnknownCycle™ — cycle detected but its nature is unclear. "
           "This may be unprecedented. Or just poorly modeled.";
  }
  llvm_unreachable("unknown cycle kind");
}

struct DevCycleDetectorPass
    : public mlir::manager::impl::DevCycleDetectorPassBase<DevCycleDetectorPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    // ── Build semantic graph ────────────────────────────────────────────────
    SemanticGraph graph;
    graph.build(mod);

    // ── Run Tarjan's SCC ────────────────────────────────────────────────────
    TarjanSCC tarjan;
    tarjan.run(graph);

    // ── Analyze SCCs ────────────────────────────────────────────────────────
    int cycleId = 0;
    for (auto &scc : tarjan.sccs) {
      // SCCs of size 1 are not cycles (unless self-loop; rare in MLIR IR).
      if (scc.size() <= 1)
        continue;

      ++numCyclesFound;
      ++cycleId;

      CycleKind kind   = classifyCycle(scc);
      StringRef desc   = describeCycle(kind);
      int64_t   length = static_cast<int64_t>(scc.size());

      // Count zombie tickets separately.
      for (Operation *op : scc)
        if (isa<jira::ReopenTicketOp>(op))
          ++numZombieTickets;

      // Emit diagnostic on the first op in the SCC.
      Operation *anchor = scc.front();
      auto diag = (length > maxCycleLength)
                      ? anchor->emitError()
                      : anchor->emitWarning();

      diag << "[DevCycle #" << cycleId << "] " << desc << "\n"
           << "  cycle length: " << length << " ops\n"
           << "  estimated escape time: ";

      if (kind == CycleKind::ZombieLoop)
        diag << "never (the ticket is immortal)\n";
      else if (length > 10)
        diag << "unknown — cycle too long to measure human suffering\n";
      else
        diag << "2–4 sprints, optimistically\n";

      diag << "  recommendation: worker.vacation";

      // Annotate cyclic ops with dev_cycle_id attribute if requested.
      if (annotate) {
        auto idAttr = IntegerAttr::get(IntegerType::get(ctx, 64), cycleId);
        for (Operation *op : scc)
          op->setAttr("dev_cycle_id", idAttr);
      }

      // Note about pivots making things worse.
      if (!suppressPivotNotes) {
        int pivotCount = 0;
        mod.walk([&](manager::PivotOp) { ++pivotCount; });
        if (pivotCount >= 3)
          anchor->emitRemark()
              << "pivot note: " << pivotCount
              << " strategy pivots detected in this module — "
                 "pivots do not break DevCycles™; "
                 "they just reframe them in a new strategic context";
      }
    }

    // If no cycles found, celebrate (guardedly).
    if (numCyclesFound == 0)
      mod.emitRemark("dev-cycle-detect: no DevCycles™ found — "
                     "impressive. Either your processes are healthy "
                     "or this pass is broken.");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_DEVCYCLEDETECTORPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass> mlir::manager::createDevCycleDetectorPass() {
  return std::make_unique<DevCycleDetectorPass>();
}
