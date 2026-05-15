//===- ManagerPasses.h - All Manager-MLIR Passes ----------------*- C++ -*-===//
//
// Declares all 8 passes in the Manager-MLIR pipeline.
// Analyses: DevCycle, Caffeine, MeetingOverhead
// Optimizations: EliminateMeetings, FastCoffee, SynergyFold, SprintRealism,
//                BurnoutPrevention
//
//===----------------------------------------------------------------------===//

#pragma once

#include "mlir/Pass/Pass.h"

namespace mlir {
namespace func { class FuncOp; }
class ModuleOp;
} // namespace mlir

namespace mlir::manager {

// Generated pass declarations and base class templates.
// Each pass gets a createXxxPass() factory and an impl::XxxPassBase<> class.
#define GEN_PASS_DECL
#include "Manager/ManagerPasses.h.inc"

/// Register all Manager-MLIR passes with the global pass registry.
/// Call this once from your main() or tool setup.
void registerManagerPasses();

} // namespace mlir::manager
