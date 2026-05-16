//===- PassRegistration.cpp - Register all Manager-MLIR Passes ------------===//
//
// Implements mlir::manager::registerManagerPasses().
// This is a thin wrapper that calls the generated registration function.
// Call once from main() before building any pass pipelines.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerPasses.h"

// Pull in the generated registration function (registerManagerMLIRPasses).
#define GEN_PASS_REGISTRATION
#include "Manager/ManagerPasses.h.inc"

void mlir::manager::registerManagerPasses() {
  // The generated function registers all 8 passes declared in ManagerPasses.td.
  registerManagerMLIRPasses();
}
