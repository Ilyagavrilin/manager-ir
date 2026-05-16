//===- JiraDialect.h - Jira Dialect C++ API ---------------------*- C++ -*-===//
//
// Single header for the Jira dialect. The Ticket is a first-class IR citizen.
// It will be reopened at least once. This is modeled at the type level.
//
//===----------------------------------------------------------------------===//

#pragma once

#include "mlir/Bytecode/BytecodeOpInterface.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Dialect.h"
#include "mlir/IR/OpDefinition.h"
#include "mlir/IR/OpImplementation.h"
#include "mlir/Interfaces/SideEffectInterfaces.h"

// clang-format off

// Generated enum declarations (TicketPriority, TicketStatus)
#include "Jira/JiraEnums.h.inc"

// Generated type declarations (Ticket, Sprint, StoryPoints, ClosedTicket)
#define GET_TYPEDEF_CLASSES
#include "Jira/JiraTypes.h.inc"

// Generated dialect class
#include "Jira/JiraDialect.h.inc"

// Generated op declarations
#define GET_OP_CLASSES
#include "Jira/JiraOps.h.inc"

// clang-format on
