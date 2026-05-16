//===- manager-opt.cpp - The Manager-MLIR optimizer tool ------------------===//
//
// Corporate dysfunction meets compiler infrastructure.
// This is manager-opt: mlir-opt for organizations.
//
//===----------------------------------------------------------------------===//

#include "Manager/ManagerDialect.h"
#include "Manager/ManagerPasses.h"
#include "Worker/WorkerDialect.h"
#include "Jira/JiraDialect.h"

#include "mlir/Dialect/Func/IR/FuncOps.h"
#include "mlir/Dialect/Func/Transforms/Passes.h"
#include "mlir/IR/Dialect.h"
#include "mlir/IR/MLIRContext.h"
#include "mlir/InitAllDialects.h"
#include "mlir/InitAllPasses.h"
#include "mlir/Pass/PassManager.h"
#include "mlir/Pass/PassRegistry.h"
#include "mlir/Support/FileUtilities.h"
#include "mlir/Tools/mlir-opt/MlirOptMain.h"

#include "llvm/Support/CommandLine.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/ToolOutputFile.h"

using namespace mlir;

// ── Pipeline presets ─────────────────────────────────────────────────────────
//
// A few canned pipelines for common use cases, registered as pipeline options.
// These mirror how real compilers offer -O0 / -O2 / -Os.

/// "The Full Corporate Experience": all analyses enabled, no optimizations.
/// Use this to observe how bad things really are.
void buildAuditPipeline(OpPassManager &pm) {
  pm.addPass(mlir::manager::createDevCycleDetectorPass());
  pm.addPass(mlir::manager::createCaffeineToxicityAnalysisPass());
  pm.addPass(mlir::manager::createMeetingOverheadAnalysisPass());
}

/// "The Optimizer": apply all sanity-restoring transformations.
/// Does not fix the underlying organizational problems. Just cleans up the IR.
void buildOptimizePipeline(OpPassManager &pm) {
  pm.addPass(mlir::manager::createSynergyFoldingPass());
  pm.addPass(mlir::manager::createEliminateRedundantMeetingsPass());
  pm.addPass(mlir::manager::createSprintRealismPass());
  pm.addPass(mlir::manager::createBurnoutPreventionPass());
}

/// "Chaos Mode" (--ffast-coffee): performance at all costs.
/// Combines coffee boost with all other opts. Do not use in production.
/// (But we both know you will.)
void buildChaosPipeline(OpPassManager &pm) {
  buildOptimizePipeline(pm);
  pm.addNestedPass<mlir::func::FuncOp>(
      mlir::manager::createCoffeeSpeculativeBoostPass());
  // Run analysis after to document the damage
  pm.addPass(mlir::manager::createCaffeineToxicityAnalysisPass());
}

int main(int argc, char **argv) {
  llvm::InitLLVM y(argc, argv);

  // Print the disclaimer. Legal made us do this.
  llvm::errs()
      << "manager-opt: Corporate Dysfunction in SSA Form\n"
      << "  Warning: --ffast-coffee may cause worker instability.\n"
      << "  Warning: --dev-cycle-detect may reveal uncomfortable truths.\n"
      << "  Warning: results of --sprint-realism may be depressing.\n\n";

  // ── Register dialects ───────────────────────────────────────────────────
  DialectRegistry registry;
  registry.insert<
      mlir::manager::ManagerDialect,
      mlir::worker::WorkerDialect,
      mlir::jira::JiraDialect,
      mlir::func::FuncDialect
  >();

  // Also register standard dialects for completeness (arith, etc.)
  registerAllDialects(registry);

  // ── Register passes ─────────────────────────────────────────────────────
  mlir::manager::registerManagerPasses();
  registerAllPasses();

  // ── Register pipeline presets ────────────────────────────────────────────
  PassPipelineRegistration<>(
      "audit",
      "Run all analysis passes. Observe corporate reality.",
      buildAuditPipeline);

  PassPipelineRegistration<>(
      "optimize",
      "Apply all sanity-restoring optimizations (no --ffast-coffee).",
      buildOptimizePipeline);

  PassPipelineRegistration<>(
      "chaos",
      "Full optimization pipeline with --ffast-coffee. Fast. Dangerous. Fun.",
      buildChaosPipeline);

  return mlir::MlirOptMain(argc, argv, "Manager-MLIR Optimizer\n", registry);
}
