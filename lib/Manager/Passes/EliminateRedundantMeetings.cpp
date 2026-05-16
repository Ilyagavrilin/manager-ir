//===- EliminateRedundantMeetings.cpp - Meeting DCE Pass ------------------===//
//
// Pattern-rewriting pass that removes manager.meeting ops using three patterns:
//
//   1. LargeGroupMeeting  — >maxProductiveAttendees attendees: eliminated.
//      No decision is made in a group that large; attendees were on their phones.
//
//   2. BackToBackMeeting  — two consecutive meetings with no productive op
//      between them: the second is removed (the first already took the time).
//
//   3. EmptyMeeting       — 0 attendees: eliminated (the platonic ideal of a
//      meeting: nobody comes, nothing is decided, nothing is lost).
//
// Runs to fixpoint via applyPatternsAndFoldGreedily.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Jira/JiraDialect.h"
#include "Worker/WorkerDialect.h"

#include "mlir/IR/PatternMatch.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"

using namespace mlir;

#define GEN_PASS_DEF_ELIMINATEREDUNDANTMEETINGSPASS
#include "Manager/ManagerPasses.h.inc"

namespace {

//===----------------------------------------------------------------------===//
// Helpers
//===----------------------------------------------------------------------===//

static bool isProductiveOp(Operation *op) {
  return isa<worker::CodeOp, worker::DebugOp, worker::TestOp,
             worker::CodeReviewOp, jira::CreateTicketOp>(op);
}

//===----------------------------------------------------------------------===//
// Pattern 1: large group
//===----------------------------------------------------------------------===//

struct LargeGroupMeetingPattern : OpRewritePattern<manager::MeetingOp> {
  int64_t maxAttendees;

  LargeGroupMeetingPattern(MLIRContext *ctx, int64_t maxAttendees)
      : OpRewritePattern(ctx, /*benefit=*/1), maxAttendees(maxAttendees) {}

  LogicalResult matchAndRewrite(manager::MeetingOp op,
                                PatternRewriter &rw) const override {
    if (static_cast<int64_t>(op.getAttendees().size()) <= maxAttendees)
      return failure();

    op.emitRemark() << "eliminate-redundant-meetings: removing "
                    << op.getAttendees().size() << "-person meeting — "
                    << "decisions at this size are made by whoever speaks "
                       "loudest; not worth modeling in IR";
    rw.eraseOp(op);
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pattern 2: back-to-back
//===----------------------------------------------------------------------===//

struct BackToBackMeetingPattern : OpRewritePattern<manager::MeetingOp> {
  explicit BackToBackMeetingPattern(MLIRContext *ctx)
      : OpRewritePattern(ctx, /*benefit=*/2) {}

  LogicalResult matchAndRewrite(manager::MeetingOp op,
                                PatternRewriter &rw) const override {
    Block *block = op->getBlock();
    if (!block || op->getIterator() == block->begin())
      return failure();

    for (auto it = std::prev(op->getIterator()); it != block->begin(); --it) {
      if (isa<manager::MeetingOp>(&*it)) {
        op.emitRemark()
            << "eliminate-redundant-meetings: removing back-to-back meeting — "
               "nothing productive happened between these two";
        rw.eraseOp(op);
        return success();
      }
      if (isProductiveOp(&*it))
        return failure();
    }
    return failure();
  }
};

//===----------------------------------------------------------------------===//
// Pattern 3: empty meeting
//===----------------------------------------------------------------------===//

struct EmptyMeetingPattern : OpRewritePattern<manager::MeetingOp> {
  explicit EmptyMeetingPattern(MLIRContext *ctx)
      : OpRewritePattern(ctx, /*benefit=*/3) {}

  LogicalResult matchAndRewrite(manager::MeetingOp op,
                                PatternRewriter &rw) const override {
    if (!op.getAttendees().empty())
      return failure();
    op.emitRemark() << "eliminate-redundant-meetings: removing 0-attendee "
                       "meeting — the platonic ideal of a meeting";
    rw.eraseOp(op);
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pass
//===----------------------------------------------------------------------===//

struct EliminateRedundantMeetingsPass
    : public mlir::manager::impl::EliminateRedundantMeetingsPassBase<
          EliminateRedundantMeetingsPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    int64_t before = 0;
    mod.walk([&](manager::MeetingOp) { ++before; });

    RewritePatternSet patterns(ctx);
    patterns.add<LargeGroupMeetingPattern>(ctx, maxProductiveAttendees);
    patterns.add<EmptyMeetingPattern>(ctx);
    if (eliminateBackToBack)
      patterns.add<BackToBackMeetingPattern>(ctx);

    if (failed(applyPatternsAndFoldGreedily(mod, std::move(patterns)))) {
      mod.emitError("eliminate-redundant-meetings: rewriter failed");
      return signalPassFailure();
    }

    // Tally savings on what remains.
    int64_t after = 0;
    mod.walk([&](manager::MeetingOp meetingOp) {
      ++after;
      personMinutesSaved += meetingOp.getDurationMinutes() *
                            static_cast<int64_t>(meetingOp.getAttendees().size());
    });
    numMeetingsEliminated = before - after;

    if (numMeetingsEliminated > 0)
      mod.emitRemark() << "eliminate-redundant-meetings: removed "
                       << numMeetingsEliminated << " of " << before
                       << " meetings — " << personMinutesSaved
                       << " theoretical person-minutes freed";
    else
      mod.emitRemark(
          "eliminate-redundant-meetings: no meetings removed — "
          "all were below the threshold OR already productive (unlikely)");
  }
};

} // anonymous namespace

std::unique_ptr<mlir::Pass>
mlir::manager::createEliminateRedundantMeetingsPass() {
  return std::make_unique<EliminateRedundantMeetingsPass>();
}
