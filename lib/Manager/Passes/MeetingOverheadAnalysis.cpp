//===- MeetingOverheadAnalysis.cpp - Meeting Overhead Analysis Pass --------===//
//
// Counts meeting ops, sums person-minutes, and computes the fraction of total
// "work time" that is consumed by meetings. Emits increasingly alarmed notes.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"
#include "Jira/JiraDialect.h"

#include "mlir/IR/Diagnostics.h"
#include "mlir/Pass/Pass.h"

using namespace mlir;

namespace {

/// Count ops that represent "productive work" (not meetings or Slack).
static bool isProductiveOp(Operation *op) {
  return isa<worker::CodeOp, worker::DebugOp, worker::TestOp,
             worker::CodeReviewOp, jira::CreateTicketOp>(op);
}

struct MeetingOverheadAnalysisPass
    : public mlir::manager::impl::MeetingOverheadAnalysisPassBase<
          MeetingOverheadAnalysisPass> {

  void runOnOperation() override {
    ModuleOp mod = getOperation();

    int64_t meetingPersonMinutes = 0;
    int64_t meetingCount         = 0;
    int64_t agendalessCount      = 0;
    int64_t productiveOpCount    = 0;
    int64_t slackMinutes         = 0;
    int64_t backToBackPairs      = 0;

    // Track the last meeting op per block for back-to-back detection.
    DenseMap<Block *, manager::MeetingOp> lastMeetingPerBlock;

    mod.walk([&](Operation *op) {
      // ── Count productive ops ─────────────────────────────────────────
      if (isProductiveOp(op)) {
        ++productiveOpCount;
        return;
      }

      // ── Analyze worker.slack ─────────────────────────────────────────
      if (auto slackOp = dyn_cast<worker::SlackOp>(op)) {
        slackMinutes += slackOp.getMinutes();
        return;
      }

      // ── Analyze manager.meeting ──────────────────────────────────────
      auto meetingOp = dyn_cast<manager::MeetingOp>(op);
      if (!meetingOp)
        return;

      ++meetingCount;
      totalMeetingMinutes +=
          meetingOp.getDurationMinutes() *
          static_cast<int64_t>(meetingOp.getAttendees().size());
      meetingPersonMinutes +=
          meetingOp.getDurationMinutes() *
          static_cast<int64_t>(meetingOp.getAttendees().size());

      if (!meetingOp.getAgenda()) {
        ++numAgendaless;
        ++agendalessCount;
        meetingOp.emitRemark()
            << "meeting-overhead: no agenda — "
               "this meeting has a 94% chance of producing only "
               "another meeting";
      }

      // Back-to-back detection: two meetings in the same block with nothing
      // productive between them.
      Block *block = op->getBlock();
      if (lastMeetingPerBlock.count(block)) {
        manager::MeetingOp prev = lastMeetingPerBlock[block];
        // Check if any productive op lies between prev and this meeting.
        bool hasProductiveBetween = false;
        for (auto it = std::next(prev->getIterator()); &*it != op; ++it)
          if (isProductiveOp(&*it)) {
            hasProductiveBetween = true;
            break;
          }
        if (!hasProductiveBetween) {
          ++backToBackPairs;
          meetingOp.emitWarning()
              << "meeting-overhead: back-to-back meeting detected — "
                 "no work happened between these two meetings; "
                 "this is the compiler equivalent of null work";
        }
      }
      lastMeetingPerBlock[block] = meetingOp;
    });

    // ── Compute overhead ratio ───────────────────────────────────────────
    // Model: each productive op = 60 min, each meeting person-minute is real.
    int64_t productiveMinutes = productiveOpCount * 60;
    int64_t totalMinutes = productiveMinutes + meetingPersonMinutes + slackMinutes;

    if (totalMinutes == 0) {
      mod.emitRemark("meeting-overhead: no work detected — "
                     "either this module is empty or everyone called in sick");
      return;
    }

    double overheadPct = 100.0 * static_cast<double>(meetingPersonMinutes) /
                         static_cast<double>(totalMinutes);

    // ── Emit the verdict ─────────────────────────────────────────────────
    auto summary = [&](auto diag) {
      diag << "meeting-overhead: " << meetingCount << " meetings, "
           << meetingPersonMinutes << " person-minutes consumed ("
           << static_cast<int>(overheadPct) << "% of total estimated work time)\n"
           << "  productive ops: " << productiveOpCount << "\n"
           << "  slack ops: " << slackMinutes << " minutes browsed\n"
           << "  agendaess meetings: " << agendalessCount << "\n"
           << "  back-to-back pairs: " << backToBackPairs;
    };

    if (overheadPct < 20.0) {
      auto diag = mod.emitRemark();
      diag << "meeting-overhead: healthy meeting culture detected ("
           << static_cast<int>(overheadPct) << "%) — suspicious.";
      summary(diag);
    } else if (overheadPct < warnThresholdPct) {
      auto diag = mod.emitRemark();
      diag << "meeting-overhead: typical overhead ("
           << static_cast<int>(overheadPct) << "%) — unfortunate but expected.";
      summary(diag);
    } else if (overheadPct < errorThresholdPct) {
      auto diag = mod.emitWarning();
      diag << "meeting-overhead: your engineers are mostly in meetings ("
           << static_cast<int>(overheadPct) << "%).";
      summary(diag);
    } else {
      auto diag = mod.emitError();
      diag << "meeting-overhead: you don't have an engineering team, "
              "you have a meeting club ("
           << static_cast<int>(overheadPct) << "% overhead).";
      summary(diag);
      diag.attachNote() << "suggestion: cancel all recurring meetings for one "
                           "week and see if anyone notices";
    }
  }
};

} // anonymous namespace

//===----------------------------------------------------------------------===//
// Pass registration
//===----------------------------------------------------------------------===//

#define GEN_PASS_DEF_MEETINGOVERHEADANALYSISPASS
#include "Manager/ManagerPasses.h.inc"

std::unique_ptr<mlir::Pass>
mlir::manager::createMeetingOverheadAnalysisPass() {
  return std::make_unique<MeetingOverheadAnalysisPass>();
}
