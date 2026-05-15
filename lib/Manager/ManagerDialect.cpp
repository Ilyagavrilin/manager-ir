//===- ManagerDialect.cpp - Manager Dialect Implementation ----------------===//
//
// Dialect initialization, type methods, and op verifiers/folders for the
// Manager dialect. The layer that gets optimized away first.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/DialectImplementation.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/Support/LogicalResult.h"

#include "llvm/ADT/TypeSwitch.h"

using namespace mlir;
using namespace mlir::manager;

//===----------------------------------------------------------------------===//
// Generated implementations
//===----------------------------------------------------------------------===//

#include "Manager/ManagerEnums.cpp.inc"

#define GET_TYPEDEF_CLASSES
#include "Manager/ManagerTypes.cpp.inc"

#define GET_OP_CLASSES
#include "Manager/ManagerOps.cpp.inc"

//===----------------------------------------------------------------------===//
// ManagerDialect initialization
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.cpp.inc"

void ManagerDialect::initialize() {
  addTypes<
#define GET_TYPEDEF_LIST
#include "Manager/ManagerTypes.cpp.inc"
  >();
  addOperations<
#define GET_OP_LIST
#include "Manager/ManagerOps.cpp.inc"
  >();
}

//===----------------------------------------------------------------------===//
// EmployeeType — extra methods
//===----------------------------------------------------------------------===//

int64_t EmployeeType::getBaseProductivity() const {
  switch (getRole()) {
  case EmployeeRole::Intern:        return 20;
  case EmployeeRole::Junior:        return 40;
  case EmployeeRole::Mid:           return 60;
  case EmployeeRole::Senior:        return 80;
  case EmployeeRole::Staff:         return 90;
  case EmployeeRole::Principal:     return 85; // spends 40% in meetings
  case EmployeeRole::Distinguished: return 75; // writing docs and giving talks
  case EmployeeRole::Fellow:        return 50; // mostly theoretical
  }
  llvm_unreachable("unknown role");
}

double EmployeeType::getSalaryMultiplier() const {
  switch (getRole()) {
  case EmployeeRole::Intern:        return 0.20;
  case EmployeeRole::Junior:        return 1.00;
  case EmployeeRole::Mid:           return 1.50;
  case EmployeeRole::Senior:        return 2.20;
  case EmployeeRole::Staff:         return 3.00;
  case EmployeeRole::Principal:     return 4.00;
  case EmployeeRole::Distinguished: return 5.50;
  case EmployeeRole::Fellow:        return 8.00; // if they exist
  }
  llvm_unreachable("unknown role");
}

//===----------------------------------------------------------------------===//
// Op verifiers
//===----------------------------------------------------------------------===//

LogicalResult HireOp::verify() {
  // Sanity check: the role attribute must match the result type.
  auto employeeType = getEmployee().getType().cast<EmployeeType>();
  if (employeeType.getRole() != getRole())
    return emitOpError("role attribute '")
           << stringifyEmployeeRole(getRole())
           << "' does not match result type role '"
           << stringifyEmployeeRole(employeeType.getRole())
           << "' — HR and engineering cannot agree on anything, apparently";
  return success();
}

LogicalResult MeetingOp::verify() {
  if (!getAgenda())
    emitWarning(getLoc(),
                "manager.meeting: no agenda provided — "
                "this meeting has a 94% chance of achieving nothing "
                "(up from the baseline of 87%)");
  if ((int64_t)getAttendees().size() > 10)
    emitWarning(getLoc(),
                "manager.meeting: ")
        << getAttendees().size()
        << " attendees — at this point, just send an email";
  return success();
}

LogicalResult PivotOp::verify() {
  auto oldType = getOldStrategy().getType().cast<StrategyType>();
  auto newType = getUpdatedStrategy().getType().cast<StrategyType>();
  if (newType.getRevision() != oldType.getRevision() + 1)
    return emitOpError("strategy revision must increment by exactly 1 — "
                       "pivots are sequential; you cannot pivot twice at once "
                       "(though management will try)");
  if (oldType.getRevision() >= 3)
    emitWarning(getLoc(),
                "manager.pivot: this is pivot #")
        << newType.getRevision()
        << " — employees have stopped updating their roadmap docs. "
           "This is fine. The docs were wrong anyway.";
  return success();
}

LogicalResult SprintOp::verify() {
  if (getCapacityPoints() <= 0)
    return emitOpError("sprint capacity must be positive — "
                       "a sprint with 0 story points is called 'a vacation' "
                       "and worker.vacation handles that");
  if (getDurationDays() < 7 || getDurationDays() > 28)
    emitWarning(getLoc(), "manager.sprint: unusual duration of ")
        << getDurationDays()
        << " days — standard sprints are 7–14 days. "
           "Longer sprints accumulate more meetings. "
           "Shorter sprints are just anxiety attacks with Jira boards.";
  return success();
}

//===----------------------------------------------------------------------===//
// Op folders
//===----------------------------------------------------------------------===//

// manager.synergize: the definitive no-op. Folds to its inputs.
LogicalResult SynergizeOp::fold(FoldAdaptor /*adaptor*/,
                                SmallVectorImpl<OpFoldResult> &results) {
  // Return each input operand directly as the corresponding result.
  // This is correct: synergy adds nothing. The optimizer agrees.
  for (Value employee : getEmployees())
    results.push_back(employee);
  return success();
}
