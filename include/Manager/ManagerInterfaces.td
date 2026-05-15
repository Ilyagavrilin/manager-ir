//===- ManagerInterfaces.td - Manager-MLIR Op Interfaces ----*- tablegen -*-===//
//
// Op interfaces shared across the manager, worker, and jira dialects.
//
//===----------------------------------------------------------------------===//

#ifndef MANAGER_INTERFACES_TD
#define MANAGER_INTERFACES_TD

include "mlir/IR/OpBase.td"

// ── ProductivityInterface ────────────────────────────────────────────────────

def ProductivityInterface : OpInterface<"ProductivityInterface"> {
  let description = [{
    Interface for ops that contribute (positively or negatively) to productivity.
    Implemented by worker ops to allow the `MeetingOverheadAnalysis` and
    `DevCycleDetector` passes to reason about productive vs. unproductive work.
  }];

  let cppNamespace = "::mlir::manager_interfaces";

  let methods = [
    InterfaceMethod<
      /*desc=*/   "Return the productivity score of this op (0–100). Negative values are allowed for morale-draining ops.",
      /*retType=*/ "int64_t",
      /*name=*/    "getProductivityScore",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return 50; }]  // average, like most of us
    >,
    InterfaceMethod<
      /*desc=*/   "Return true if this op produces something a user would notice.",
      /*retType=*/ "bool",
      /*name=*/    "isActuallyWorking",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return true; }]
    >
  ];
}

// ── BurnoutRiskInterface ─────────────────────────────────────────────────────

def BurnoutRiskInterface : OpInterface<"BurnoutRiskInterface"> {
  let description = [{
    Interface for ops that affect worker morale. The `BurnoutPreventionPass`
    uses this interface to compute cumulative morale drain per worker and insert
    `worker.vacation` ops before the drain exceeds the burnout threshold.
  }];

  let cppNamespace = "::mlir::manager_interfaces";

  let methods = [
    InterfaceMethod<
      /*desc=*/   "Return the morale delta caused by this op (negative = drain, positive = boost).",
      /*retType=*/ "int64_t",
      /*name=*/    "getMoraleDelta",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return -1; }]  // most ops are mildly demoralizing
    >,
    InterfaceMethod<
      /*desc=*/   "Return true if this op is so demoralizing that a vacation should be scheduled immediately after.",
      /*retType=*/ "bool",
      /*name=*/    "requiresImmediateVacation",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return false; }]
    >
  ];
}

// ── TimeConsumingInterface ───────────────────────────────────────────────────

def TimeConsumingInterface : OpInterface<"TimeConsumingInterface"> {
  let description = [{
    Interface for ops that consume calendar time without necessarily producing IR
    results. Implemented by `manager.meeting` and `worker.slack`.
    Used by `MeetingOverheadAnalysis` to compute meeting overhead percentage.
  }];

  let cppNamespace = "::mlir::manager_interfaces";

  let methods = [
    InterfaceMethod<
      /*desc=*/   "Return the total person-minutes consumed by this op.",
      /*retType=*/ "int64_t",
      /*name=*/    "getPersonMinutesConsumed",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return 60; }]  // default: one hour of your life
    >,
    InterfaceMethod<
      /*desc=*/   "Return true if this op produces any actionable outcome.",
      /*retType=*/ "bool",
      /*name=*/    "hasActionableOutcome",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return false; }]  // meetings rarely do
    >
  ];
}

// ── CycleParticipantInterface ────────────────────────────────────────────────

def CycleParticipantInterface : OpInterface<"CycleParticipantInterface"> {
  let description = [{
    Interface for ops that can participate in a DevCycle™. The `DevCycleDetector`
    pass identifies edges in the dependency graph by querying this interface.

    An op participates in a cycle when its outputs feed (directly or transitively)
    back into one of its inputs — the classic sign of a team trapped in an
    eternal loop.
  }];

  let cppNamespace = "::mlir::manager_interfaces";

  let methods = [
    InterfaceMethod<
      /*desc=*/   "Return the cycle weight of this op: how much it contributes to cycle severity (1 = normal; higher = worse).",
      /*retType=*/ "int64_t",
      /*name=*/    "getCycleWeight",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return 1; }]
    >,
    InterfaceMethod<
      /*desc=*/   "Return true if this op is a known cycle entry point (e.g., worker.code, jira.create_ticket).",
      /*retType=*/ "bool",
      /*name=*/    "isCycleEntryPoint",
      /*args=*/    (ins),
      /*methodBody=*/ "",
      /*defaultImpl=*/ [{ return false; }]
    >
  ];
}

#endif // MANAGER_INTERFACES_TD
