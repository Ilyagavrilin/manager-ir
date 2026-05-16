//===- MeetingOverheadAnalysis.cpp - Meeting Overhead Analysis Pass --------===//
//
// Counts meeting person-minutes vs productive op time and emits a verdict:
//   < 20%   — healthy (suspicious)
//   20–40%  — typical (unfortunate)
//   40–70%  — warning: your engineers are mostly in meetings
//   > 70%   — error: you don't have an engineering team, you have a meeting club
//
// Also detects back-to-back meetings and agendaess meetings.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"
#include "Jira/JiraDialect.h"

#include "mlir/Pass/Pass.h"
#include "mlir/IR/BuiltinOps.h"
#include "mlir/Dialect/Func/IR/FuncOps.h"

using namespace mlir;

namespace mlir::manager {
#define GEN_PASS_DEF_MEETINGOVERHEADANALYSISPASS
#include "Manager/ManagerPasses.h.inc"
} // namespace mlir::manager

namespace mlir::manager {

static bool isProductiveOp(Operation *op) {
  return isa<worker::CodeOp, worker::DebugOp, worker::TestOp,
             worker::CodeReviewOp, jira::CreateTicketOp>(op);
}

struct MeetingOverheadAnalysisPass
    : public mlir::manager::impl::MeetingOverheadAnalysisPassBase<
          MeetingOverheadAnalysisPass> {
  using Base::Base;
  void runOnOperation() override {
    ModuleOp mod = getOperation();

    int64_t meetingPersonMinutes = 0;
    int64_t meetingCount         = 0;
    int64_t productiveOpCount    = 0;
    int64_t slackMinutes         = 0;
    int64_t backToBackPairs      = 0;
    int64_t agendalessCount      = 0;

    DenseMap<Block *, MeetingOp> lastMeeting;

    mod.walk([&](Operation *op) {
      if (isProductiveOp(op)) {
        ++productiveOpCount;
        return;
      }

      if (auto slackOp = dyn_cast<worker::SlackOp>(op)) {
        slackMinutes += slackOp.getMinutes();
        return;
      }

      auto meetingOp = dyn_cast<MeetingOp>(op);
      if (!meetingOp)
        return;

      ++meetingCount;
      int64_t personMins = meetingOp.getDurationMinutes() *
                           static_cast<int64_t>(meetingOp.getAttendees().size());
      meetingPersonMinutes += personMins;
      totalMeetingMinutes  += personMins;

      if (!meetingOp.getAgenda()) {
        ++numAgendaless;
        ++agendalessCount;
        meetingOp.emitRemark()
            << "meeting-overhead: no agenda — "
               "94% chance this produces only a follow-up meeting";
      }

      Block *block = op->getBlock();
      if (auto prev = lastMeeting.lookup(block)) {
        bool hasWorkBetween = false;
        for (auto it = std::next(prev->getIterator()); &*it != op; ++it)
          if (isProductiveOp(&*it)) {
            hasWorkBetween = true;
            break;
          }
        if (!hasWorkBetween) {
          ++backToBackPairs;
          meetingOp.emitWarning()
              << "meeting-overhead: back-to-back meeting — "
                 "no work happened between these two; classic";
        }
      }
      lastMeeting[block] = meetingOp;
    });

    int64_t productiveMinutes = productiveOpCount * 60;
    int64_t totalMinutes = productiveMinutes + meetingPersonMinutes + slackMinutes;

    if (totalMinutes == 0) {
      mod.emitRemark("meeting-overhead: no work detected (or everyone's on PTO)");
      return;
    }

    double pct = 100.0 * static_cast<double>(meetingPersonMinutes) /
                 static_cast<double>(totalMinutes);

    auto emitSummary = [&](auto &&diag) {
      diag << "meeting-overhead: " << meetingCount << " meetings, "
           << meetingPersonMinutes << " person-minutes ("
           << static_cast<int>(pct) << "% overhead)\n"
           << "  productive ops : " << productiveOpCount << "\n"
           << "  slack minutes  : " << slackMinutes << "\n"
           << "  no-agenda      : " << agendalessCount << "\n"
           << "  back-to-back   : " << backToBackPairs;
    };

    if (pct < 20.0)
      emitSummary(mod.emitRemark()
                  << "meeting-overhead: healthy (" << static_cast<int>(pct)
                  << "%) — suspicious. ");
    else if (pct < warnThresholdPct)
      emitSummary(mod.emitRemark()
                  << "meeting-overhead: typical overhead ("
                  << static_cast<int>(pct) << "%). ");
    else if (pct < errorThresholdPct)
      emitSummary(mod.emitWarning()
                  << "meeting-overhead: your engineers are mostly in meetings ("
                  << static_cast<int>(pct) << "%). ");
    else {
      auto d = mod.emitError()
               << "meeting-overhead: you don't have an engineering team, "
                  "you have a meeting club ("
               << static_cast<int>(pct) << "%). ";
      emitSummary(d);
      d.attachNote() << "try: cancel all recurring meetings for one week";
    }
  }
};

} // namespace mlir::manager
