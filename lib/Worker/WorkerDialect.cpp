//===- WorkerDialect.cpp - Worker Dialect Implementation ------------------===//
//
// Dialect initialization, type storage extras, and op verifiers/folders for
// the Worker dialect. Where the actual work happens (unlike management ops).
//
//===----------------------------------------------------------------------===//

#include "Worker/WorkerDialect.h"

#include "mlir/IR/Builders.h"
#include "mlir/IR/DialectImplementation.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/Support/LogicalResult.h"

#include "llvm/ADT/TypeSwitch.h"

using namespace mlir;
using namespace mlir::worker;

//===----------------------------------------------------------------------===//
// Generated implementations
//===----------------------------------------------------------------------===//

// Enum string conversion tables
#include "Worker/WorkerEnums.cpp.inc"

// Dialect printer/parser for types
#define GET_TYPEDEF_CLASSES
#include "Worker/WorkerTypes.cpp.inc"

// Op implementations (builders, etc.)
#define GET_OP_CLASSES
#include "Worker/WorkerOps.cpp.inc"

//===----------------------------------------------------------------------===//
// WorkerDialect initialization
//===----------------------------------------------------------------------===//

#include "Worker/WorkerDialect.cpp.inc"

void WorkerDialect::initialize() {
  addTypes<
#define GET_TYPEDEF_LIST
#include "Worker/WorkerTypes.cpp.inc"
  >();

  addOperations<
#define GET_OP_LIST
#include "Worker/WorkerOps.cpp.inc"
  >();
}

//===----------------------------------------------------------------------===//
// HumanType — extra methods
//===----------------------------------------------------------------------===//

int64_t HumanType::baseProductivity() const {
  switch (getSkill()) {
  case SkillLevel::Intern:  return 20;
  case SkillLevel::Junior:  return 40;
  case SkillLevel::Mid:     return 60;
  case SkillLevel::Senior:  return 80;
  case SkillLevel::Staff:   return 90;
  }
  llvm_unreachable("unknown skill level");
}

double HumanType::bugIntroductionRate() const {
  switch (getSkill()) {
  case SkillLevel::Intern:  return 0.60;
  case SkillLevel::Junior:  return 0.40;
  case SkillLevel::Mid:     return 0.25;
  case SkillLevel::Senior:  return 0.15;
  case SkillLevel::Staff:   return 0.10;
  }
  llvm_unreachable("unknown skill level");
}

//===----------------------------------------------------------------------===//
// TestResultType — custom assembly format
//===----------------------------------------------------------------------===//

Type TestResultType::parse(AsmParser &parser) {
  if (parser.parseLess())
    return {};
  bool passed;
  if (succeeded(parser.parseOptionalKeyword("pass")))
    passed = true;
  else if (succeeded(parser.parseOptionalKeyword("fail")))
    passed = false;
  else {
    parser.emitError(parser.getCurrentLocation(),
                     "expected 'pass' or 'fail' — "
                     "tests have exactly two outcomes, and 'maybe' is not one of them");
    return {};
  }
  if (parser.parseGreater())
    return {};
  return get(parser.getContext(), passed);
}

void TestResultType::print(AsmPrinter &printer) const {
  printer << "<" << (getPassed() ? "pass" : "fail") << ">";
}

//===----------------------------------------------------------------------===//
// StoryPoints isFibonacci — also defined here since it's worker-adjacent logic
// (moved to JiraDialect.cpp, declared here for completeness)
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Op verifiers
//===----------------------------------------------------------------------===//

LogicalResult ExtractBugOp::verify() {
  auto resultType = getFailedResult().getType().dyn_cast<TestResultType>();
  if (!resultType)
    return emitOpError("expected worker.test_result type for input");
  if (resultType.getPassed())
    return emitOpError(
        "cannot extract a bug from a passing test — "
        "congratulations on your green tests, please stop trying to find bugs "
        "in code that works");
  return success();
}

LogicalResult CaffeineDoseOp::verify() {
  if (getMg() <= 0)
    return emitOpError("caffeine dose must be positive (got ")
           << getMg() << "mg) — "
           << "negative caffeine is called 'sleep'; use worker.vacation instead";
  if (getMg() > 1000)
    return emitOpError("caffeine dose of ") << getMg()
           << "mg exceeds human tolerance — "
           << "this is not a feature, this is a medical emergency";
  return success();
}

LogicalResult VacationOp::verify() {
  if (getDays() < 1)
    return emitOpError("vacation must be at least 1 day — "
                       "'half a day on Friday' does not count");

  // Check that we are not inside a manager.sprint region.
  // Walk up the parent op chain looking for a sprint.
  Operation *parent = (*this)->getParentOp();
  while (parent) {
    if (parent->getName().getStringRef() == "manager.sprint")
      return emitOpError(
          "worker.vacation cannot appear inside a manager.sprint region — "
          "sprints are sacred, apparently; please schedule vacation between "
          "sprints like a normal human being");
    parent = parent->getParentOp();
  }
  return success();
}

//===----------------------------------------------------------------------===//
// Op folders
//===----------------------------------------------------------------------===//

// worker.caffeine_dose(N) folds to the IntegerAttr — it's a constant.
OpFoldResult CaffeineDoseOp::fold(FoldAdaptor /*adaptor*/) {
  return getContext()
      ->getOrLoadDialect<WorkerDialect>(), // ensure dialect loaded
      IntegerAttr::get(IntegerType::get(getContext(), 64), getMg());
}

// worker.slack(%w) folds to %w — nothing was accomplished.
OpFoldResult SlackOp::fold(FoldAdaptor /*adaptor*/) {
  return getWorker(); // %same_worker == %worker. Accurate.
}

//===----------------------------------------------------------------------===//
// WorkerOps.cpp (stub implementations for other files)
//===----------------------------------------------------------------------===//

// lib/Worker/WorkerOps.cpp and lib/Worker/WorkerTypes.cpp are merged here
// for simplicity. The CMakeLists references them; create empty shims.
