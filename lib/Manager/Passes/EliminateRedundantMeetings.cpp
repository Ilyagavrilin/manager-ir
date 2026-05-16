//===- EliminateRedundantMeetings.cpp - Meeting DCE Pass ------------------===//
//
// Pattern-rewriting pass that removes manager.meeting ops that are provably
// useless. Uses the PatternRewriter infrastructure with two patterns:
//
//   1. LargeGroupMeetingPattern  — meetings with >maxProductiveAttendees
//      are eliminated. No decisions are made; attendees were on their phones.
//
//   2. BackToBackMeetingPattern  — two consecutive meetings with no productive
//      work between them are merged/eliminated.
//
// The pass uses applyPatternsAndFoldGreedily to run until fixpoint.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"

#include "mlir/IR/PatternMatch.h"
#include "mlir/Transforms/GreedyPatternRewriteDriver.h"

using namespace mlir;

namespace {

//===----------------------------------------------------------------------===//
// Pattern 1: Large-group meeting elimination
//===----------------------------------------------------------------------===//

struct LargeGroupMeetingPattern : public OpRewritePattern<manager::MeetingOp> {
  int64_t maxAttendees;
  explicit LargeGroupMeetingPattern(MLIRContext *ctx, int64_t maxAttendees)
      : OpRewritePattern<manager::MeetingOp>(ctx, /*benefit=*/1),
        maxAttendees(maxAttendees) {}

  LogicalResult matchAndRewrite(manager::MeetingOp meetingOp,
                                PatternRewriter &rewriter) const override {
    int64_t attendeeCount =
        static_cast<int64_t>(meetingOp.getAttendees().size());

    if (attendeeCount <= maxAttendees)
      return failure(); // meeting small enough to be potentially useful

    // Emit a note recording why this meeting was eliminated.
    meetingOp.emitRemark()
        << "eliminate-redundant-meetings: removing meeting with "
        << attendeeCount << " attendees (max productive size: " << maxAttendees
        << ") — at this size, decisions are made by whoever speaks loudest, "
           "which is not worth modeling in IR";

    // Remove the meeting. Attendees lose the time regardless; this is
    // modeled externally (i.e., in reality, which the compiler cannot fix).
    rewriter.eraseOp(meetingOp);
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pattern 2: Back-to-back meeting elimination
//===----------------------------------------------------------------------===//

/// A back-to-back meeting is a manager.meeting immediately preceded by another
/// manager.meeting with no productive ops between them. We remove the second
/// one (the first one already set the tone; the second is just suffering).
struct BackToBackMeetingPattern : public OpRewritePattern<manager::MeetingOp> {
  explicit BackToBackMeetingPattern(MLIRContext *ctx)
      : OpRewritePattern<manager::MeetingOp>(ctx, /*benefit=*/2) {}

  LogicalResult matchAndRewrite(manager::MeetingOp meetingOp,
                                PatternRewriter &rewriter) const override {
    // Find the previous non-trivial op in the same block.
    Block *block = meetingOp->getBlock();
    if (!block)
      return failure();

    auto it = meetingOp->getIterator();
    if (it == block->begin())
      return failure();

    // Walk backwards over the block looking for another meeting op, stopping
    // if we find any productive op in between.
    --it;
    while (it != block->begin()) {
      Operation *prev = &*it;
      if (isa<manager::MeetingOp>(prev)) {
        // Found a preceding meeting with nothing productive between.
        meetingOp.emitRemark()
            << "eliminate-redundant-meetings: removing back-to-back meeting — "
               "the first meeting already took the time; "
               "this one is just ambient suffering";
        rewriter.eraseOp(meetingOp);
        return success();
      }
      // If there's a productive op in between, stop — the second meeting
      // might at least be discussing something real.
      if (isa<worker::CodeOp, worker::DebugOp, worker::TestOp,
              jira::CreateTicketOp>(prev))
        return failure();
      --it;
    }
    return failure();
  }
};

//===----------------------------------------------------------------------===//
// Pattern 3: Zero-attendee meeting (shouldn't exist, but verify anyway)
//===----------------------------------------------------------------------===//

struct EmptyMeetingPattern : public OpRewritePattern<manager::MeetingOp> {
  explicit EmptyMeetingPattern(MLIRContext *ctx)
      : OpRewritePattern<manager::MeetingOp>(ctx, /*benefit=*/3) {}

  LogicalResult matchAndRewrite(manager::MeetingOp meetingOp,
                                PatternRewriter &rewriter) const override {
    if (!meetingOp.getAttendees().empty())
      return failure();
    meetingOp.emitRemark()
        << "eliminate-redundant-meetings: removing meeting with 0 attendees — "
           "this is the platonic ideal of a meeting: nobody comes, "
           "nothing is decided, nothing is lost";
    rewriter.eraseOp(meetingOp);
    return success();
  }
};

//===----------------------------------------------------------------------===//
// Pass implementation
//===----------------------------------------------------------------------===//

struct EliminateRedundantMeetingsPass
    : public mlir::manager::impl::EliminateRedundantMeetingsPassBase<
          EliminateRedundantMeetingsPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();
    MLIRContext *ctx = mod.getContext();

    // ── Count meetings before transformation ─────────────────────────────
    int64_t meetingsBefore = 0;
    mod.walk([&](manager::MeetingOp) { ++meetingsBefore; });

    // ── Set up patterns ───────────────────────────────────────────────────
    RewritePatternSet patterns(ctx);
    patterns.add<LargeGroupMeetingPattern>(ctx, maxProductiveAttendees);
    if (eliminateBackToBack)
      patterns.add<BackToBackMeetingPattern>(ctx);
    patterns.add<EmptyMeetingPattern>(ctx);

    // ── Apply to fixpoint ─────────────────────────────────────────────────
    // GreedyPatternRewriteDriver repeatedly applies patterns until no more
    // match — perfect for cascading back-to-back eliminations.
    if (failed(applyPatternsAndFoldGreedily(mod, std::move(patterns)))) {
      mod.emitError("eliminate-redundant-meetings: rewriter failed — "
                    "this is ironic given that the pass is supposed to "
                    "eliminate redundancy");
      return signalPassFailure();
    }

    // ── Count meetings after and report savings ────────────────────────────
    int64_t meetingsAfter = 0;
    mod.walk([&](manager::MeetingOp meetingOp) {
      ++meetingsAfter;
      // Update the statistic for remaining meetings' person-minutes.
      personMinutesSaved +=
          meetingOp.getDurationMinutes() *
          static_cast<int64_t>(meetingOp.getAttendees().size());
    });

    numMeetingsEliminated = meetingsBefore - meetingsAfter;

    if (numMeetingsEliminated > 0)
      mod.emitRemark()
          << "eliminate-redundant-meetings: removed " << numMeetingsEliminated
          << " of " << meetingsBefore << " meetings — "
          << personMinutesSaved
          << " theoretical person-minutes saved (actual time still lost to "
             "context switching)";
    else
      mod.emitRemark(
          "eliminate-redundant-meetings: no meetings eliminated — "
          "all meetings were below the attendee threshold OR back-to-back "
          "elimination was disabled; your calendar is on your own");
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_ELIMINATEREDUNDANTMEETINGSPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass>
mlir::manager::createEliminateRedundantMeetingsPass() {
  return std::make_unique<EliminateRedundantMeetingsPass>();
}
