//===- PassRegistration.cpp - Register all Manager-MLIR Passes ------------===//
//
// Implements mlir::manager::registerManagerPasses().
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"

namespace mlir::manager {

// The generated registration block calls createXxxPass() unqualified,
// so it must be expanded inside the mlir::manager namespace.
#define GEN_PASS_REGISTRATION
#include "Manager/ManagerPasses.h.inc"

void registerManagerPasses() { registerManagerMLIRPasses(); }

} // namespace mlir::manager
