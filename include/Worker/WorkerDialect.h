//===- WorkerDialect.h - Worker Dialect C++ API -----------------*- C++ -*-===//
//
// Single header for the Worker dialect. Include this to use any worker type,
// op, or enum. The humans behind the commits deserve at least one clean header.
//
//===----------------------------------------------------------------------===//

#pragma once

#include "mlir/Bytecode/BytecodeOpInterface.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Dialect.h"
#include "mlir/IR/OpDefinition.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/Interfaces/InferTypeOpInterface.h"
#include "mlir/Interfaces/SideEffectInterfaces.h"

// clang-format off

// Generated enum declarations (SkillLevel, BugSeverity)
#include "Worker/WorkerEnums.h.inc"

// Generated type declarations (Human, Commit, Bug, TestResult, Caffeine)
#define GET_TYPEDEF_CLASSES
#include "Worker/WorkerTypes.h.inc"

// Generated dialect class
#include "Worker/WorkerDialect.h.inc"

// Generated op declarations
#define GET_OP_CLASSES
#include "Worker/WorkerOps.h.inc"

// clang-format on
