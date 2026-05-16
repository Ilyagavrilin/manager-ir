#!/usr/bin/env bash
# demo.sh — Run the full Manager-MLIR demo pipeline.
# Usage: ./demo.sh [build_dir]
#
# Shows all 8 passes running on the "Sprint from Hell" demo program.
# Requires: nix develop (or manual LLVM 18 setup) + built manager-opt.

set -euo pipefail

BUILD_DIR="${1:-build}"
OPT="${BUILD_DIR}/tools/manager-opt/manager-opt"

if [[ ! -x "$OPT" ]]; then
  echo "manager-opt not found at $OPT"
  echo "Build first:"
  echo "  mkdir -p build && cd build"
  echo "  cmake .. -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo"
  echo "  ninja manager-opt"
  exit 1
fi

SPRINT="test/Manager/full_pipeline.mlir"

divider() { printf '\n%.0s─' {1..72}; echo; }

echo ""
echo "═══════════════════════════════════════════════════════════════════════"
echo "  Manager-MLIR: Corporate Dysfunction in SSA Form"
echo "  Full pipeline demo on: ${SPRINT}"
echo "═══════════════════════════════════════════════════════════════════════"

# ── 1. Analysis only: what is wrong with this program? ───────────────────────
divider
echo "STEP 1: Audit (all analyses, no optimizations)"
divider
"$OPT" "$SPRINT" \
  --dev-cycle-detect \
  --caffeine-toxicity \
  --meeting-overhead \
  2>&1 || true

# ── 2. Optimization only: fix what can be fixed ──────────────────────────────
divider
echo "STEP 2: Optimization (synergy fold + meeting elimination + sprint realism)"
divider
"$OPT" "$SPRINT" \
  --synergy-fold \
  --eliminate-redundant-meetings \
  --sprint-realism \
  --burnout-prevention \
  2>&1 || true

# ── 3. The chaos mode: --ffast-coffee ────────────────────────────────────────
divider
echo "STEP 3: CHAOS MODE (--ffast-coffee + all optimizations)"
echo "        ⚠ This will induce caffeine-related incidents"
divider
"$OPT" "$SPRINT" \
  --synergy-fold \
  --eliminate-redundant-meetings \
  --sprint-realism \
  --burnout-prevention \
  --ffast-coffee \
  --dev-cycle-detect \
  --caffeine-toxicity \
  2>&1 || true

# ── 4. Print the optimized IR ─────────────────────────────────────────────────
divider
echo "STEP 4: Print optimized IR (after all transforms)"
divider
"$OPT" "$SPRINT" \
  --synergy-fold \
  --eliminate-redundant-meetings \
  --sprint-realism \
  2>&1

divider
echo "Demo complete. The DevCycle™ continues regardless."
echo ""
