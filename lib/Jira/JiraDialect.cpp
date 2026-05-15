//===- JiraDialect.cpp - Jira Dialect Implementation ----------------------===//
//
// Dialect initialization, type methods, and op verifiers for the Jira dialect.
// Tickets open. Tickets close. Tickets reopen. This is the DevCycle™.
//
//===----------------------------------------------------------------------===//

#include "Jira/JiraDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/DialectImplementation.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/Support/LogicalResult.h"

#include "llvm/ADT/TypeSwitch.h"

using namespace mlir;
using namespace mlir::jira;

//===----------------------------------------------------------------------===//
// Generated implementations
//===----------------------------------------------------------------------===//

#include "Jira/JiraEnums.cpp.inc"

#define GET_TYPEDEF_CLASSES
#include "Jira/JiraTypes.cpp.inc"

#define GET_OP_CLASSES
#include "Jira/JiraOps.cpp.inc"

//===----------------------------------------------------------------------===//
// JiraDialect initialization
//===----------------------------------------------------------------------===//

#include "Jira/JiraDialect.cpp.inc"

void JiraDialect::initialize() {
  addTypes<
#define GET_TYPEDEF_LIST
#include "Jira/JiraTypes.cpp.inc"
  >();
  addOperations<
#define GET_OP_LIST
#include "Jira/JiraOps.cpp.inc"
  >();
}

//===----------------------------------------------------------------------===//
// StoryPointsType — Fibonacci enforcement
//===----------------------------------------------------------------------===//

bool StoryPointsType::isFibonacci(int64_t n) {
  // Valid Fibonacci story points (Scrum standard planning poker values)
  static const int64_t kFibonacci[] = {0, 1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144};
  for (int64_t f : kFibonacci)
    if (f == n)
      return true;
  return false;
}

// Round up to the next Fibonacci number (used by SprintRealismPass).
int64_t nextFibonacciAbove(int64_t n) {
  const int64_t kFib[] = {1, 2, 3, 5, 8, 13, 21, 34, 55, 89, 144, 233};
  for (int64_t f : kFib)
    if (f >= n)
      return f;
  return n; // beyond our scale; leave it
}

//===----------------------------------------------------------------------===//
// Op verifiers
//===----------------------------------------------------------------------===//

LogicalResult CreateTicketOp::verify() {
  // A gentle reminder about priority inflation.
  if (getPriority() == TicketPriority::Blocker)
    emitWarning(getLoc(),
                "jira.create_ticket: priority 'blocker' detected — "
                "are you sure? Empirical data shows 100% of tickets are filed "
                "as 'blocker' regardless of actual severity. Just saying.");
  if (getTitle().empty())
    return emitOpError("ticket title cannot be empty — "
                       "at least write 'it broken' so we know what to ignore");
  return success();
}

LogicalResult AssignOp::verify() {
  // Warn when assigning a blocker to an intern.
  auto assigneeType = getAssignee().getType();
  if (auto humanType = assigneeType.dyn_cast<worker::HumanType>()) {
    if (humanType.getSkill() == worker::SkillLevel::Intern) {
      auto ticketType = getTicket().getType().cast<TicketType>();
      if (ticketType.getPriority() == TicketPriority::Blocker ||
          ticketType.getPriority() == TicketPriority::Critical)
        emitWarning(getLoc(),
                    "jira.assign: assigning high-priority ticket to intern — "
                    "this will be educational. Possibly for everyone.");
    }
  }
  return success();
}

LogicalResult ReopenTicketOp::verify() {
  auto closedType = getClosedTicket().getType().cast<ClosedTicketType>();
  uint32_t count = closedType.getReopenCount();

  if (count == 0)
    emitRemark(getLoc(), "jira.reopen_ticket: Oh no.");
  else if (count == 1)
    emitRemark(getLoc(), "jira.reopen_ticket: Not again.");
  else if (count >= 2)
    emitWarning(getLoc(),
                "jira.reopen_ticket: This ticket is now a zombie. "
                "It cannot be killed. It will live in the backlog forever, "
                "haunting your velocity metrics.");
  return success();
}

LogicalResult EstimateOp::verify() {
  int64_t points = getPoints();
  if (!StoryPointsType::isFibonacci(points))
    return emitOpError("story point estimate '")
           << points << "' is not a Fibonacci number — "
           << "planning poker exists for a reason; "
           << "use 1, 2, 3, 5, 8, 13, 21, 34, or 55. "
           << "If you need 42, your task is too large.";
  if (points > 21)
    emitWarning(getLoc(),
                "jira.estimate: story points > 21 detected (got ")
        << points << ") — "
        << "this task should be split into smaller tickets. "
        << "You won't, but you should.";
  return success();
}

LogicalResult SprintStartOp::verify() {
  // The sprint is always overcommitted. We just verify and warn.
  // (We can't know total points without running estimates; warn generically.)
  if (getTickets().empty())
    return emitOpError("cannot start a sprint with no tickets — "
                       "what would you even do? Think? Unacceptable.");
  emitRemark(getLoc(),
             "jira.sprint_start: sprint started — "
             "may the odds be ever in your favor (they won't be)");
  return success();
}

LogicalResult SprintOvercommitOp::verify() {
  // Count how many times this sprint has been overcommitted.
  // We look at the def chain: sprint → overcommit → overcommit → ...
  int overcommitCount = 0;
  Value current = getSprint();
  while (auto *defOp = current.getDefiningOp()) {
    if (auto oc = dyn_cast<SprintOvercommitOp>(defOp)) {
      ++overcommitCount;
      current = oc.getSprint();
    } else {
      break;
    }
  }

  if (overcommitCount == 0)
    emitWarning(getLoc(),
                "jira.sprint_overcommit: sprint is now overcommitted. "
                "Justification: '" +
                    (getJustification() ? getJustification()->str()
                                        : "none provided") +
                    "'");
  else if (overcommitCount == 1)
    emitWarning(getLoc(), "jira.sprint_overcommit: seriously?");
  else
    emitError(getLoc(),
              "jira.sprint_overcommit: the sprint cannot physically contain "
              "more work — this is not a suggestion, this is physics")
        .attachNote()
        .append("previous overcommit count: ", overcommitCount);

  return success();
}

LogicalResult SprintEndOp::verify() {
  // Verify that carried_over is non-empty (it always is).
  if (getCarriedOver().empty())
    emitWarning(getLoc(),
                "jira.sprint_end: carried_over is empty — "
                "did you actually finish everything? "
                "Statistically improbable. Check your estimates.");
  return success();
}

//===----------------------------------------------------------------------===//
// Op folders
//===----------------------------------------------------------------------===//

// jira.estimate constant-folds: the output type carries the points value.
OpFoldResult EstimateOp::fold(FoldAdaptor /*adaptor*/) {
  // Can't fold without knowing the ticket; return nullptr (no fold possible).
  return {};
}
