//===- ManagerDialect.h - Manager Dialect C++ API ---------------*- C++ -*-===//
//
// Single header for the Manager dialect. High-level orchestration; first thing
// the optimizer removes. Include this to represent corporate reality in IR.
//
//===----------------------------------------------------------------------===//

#pragma once

#include "mlir/Bytecode/BytecodeOpInterface.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Dialect.h"
#include "mlir/IR/OpDefinition.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/IR/RegionKindInterface.h"
#include "mlir/Interfaces/CallInterfaces.h"
#include "mlir/Interfaces/SideEffectInterfaces.h"

#include "Jira/JiraDialect.h"
#include "Worker/WorkerDialect.h"

// clang-format off

// Generated enum declarations (EmployeeRole, CompanyStrategy)
#include "Manager/ManagerEnums.h.inc"

// Generated type declarations (Employee, Budget, Strategy, Promise, Deliverable)
#define GET_TYPEDEF_CLASSES
#include "Manager/ManagerTypes.h.inc"

// Generated dialect class
#include "Manager/ManagerDialect.h.inc"

// Generated op declarations
#define GET_OP_CLASSES
#include "Manager/ManagerOps.h.inc"

// clang-format on
