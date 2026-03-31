#!/usr/bin/env bash
# generate-dashboard.sh — Compile all pipeline outputs into operational dashboards.
# Reads: workspace/ (all outputs from previous phases)
# Writes: output/dashboard.md, output/dashboard.json

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE="$PROJECT_ROOT/workspace"
OUTPUT_DIR="$PROJECT_ROOT/output"

echo "=== Generating Warehouse Optimization Dashboard ==="
mkdir -p "$OUTPUT_DIR"

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
DATE_HUMAN=$(date -u +"%B %d, %Y")

# ── Read available metrics ───────────────────────────────────────────────────

# Efficiency report
PICK_BEFORE="N/A"; PICK_AFTER="N/A"; PICK_REDUCTION="N/A"
TRAVEL_BEFORE="N/A"; TRAVEL_AFTER="N/A"; TRAVEL_REDUCTION="N/A"
THROUGHPUT_BEFORE="N/A"; THROUGHPUT_AFTER="N/A"; THROUGHPUT_IMPROVEMENT="N/A"
MOVE_COST="N/A"; ANNUAL_SAVINGS="N/A"; PAYBACK="N/A"

if [[ -f "$WORKSPACE/efficiency-report.yaml" ]]; then
  PICK_BEFORE=$(grep "before_mean_seconds:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}' | head -1)
  PICK_AFTER=$(grep "after_mean_seconds:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}' | head -1)
  PICK_REDUCTION=$(grep "reduction_pct:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}' | head -1)
  PAYBACK=$(grep "payback_months:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}')
  ANNUAL_SAVINGS=$(grep "annual_labor_savings:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}')
  MOVE_COST=$(grep "move_cost_total:" "$WORKSPACE/efficiency-report.yaml" | awk '{print $2}')
fi

# Slotting plan
TOTAL_MOVES="N/A"; OPT_SCORE="N/A"
if [[ -f "$WORKSPACE/slotting-plan.yaml" ]]; then
  TOTAL_MOVES=$(grep "^total_moves:" "$WORKSPACE/slotting-plan.yaml" | awk '{print $2}')
  OPT_SCORE=$(grep "^optimization_score:" "$WORKSPACE/slotting-plan.yaml" | awk '{print $2}')
fi

# Move plan
FORKLIFT_HRS="N/A"; PICKER_HRS="N/A"; DURATION_DAYS="N/A"
if [[ -f "$WORKSPACE/move-plan.yaml" ]]; then
  FORKLIFT_HRS=$(grep "estimated_forklift_hours:" "$WORKSPACE/move-plan.yaml" | awk '{print $2}')
  PICKER_HRS=$(grep "estimated_picker_hours:" "$WORKSPACE/move-plan.yaml" | awk '{print $2}')
  DURATION_DAYS=$(grep "estimated_duration_days:" "$WORKSPACE/move-plan.yaml" | awk '{print $2}')
fi

# Reconciliation
CLEARED_MOVES="N/A"; HOLD_MOVES="N/A"; VARIANCE_COUNT="N/A"
if [[ -f "$WORKSPACE/reconciliation/move-clearance.yaml" ]]; then
  CLEARED_MOVES=$(grep -c "status: cleared" "$WORKSPACE/reconciliation/move-clearance.yaml" || echo "0")
  HOLD_MOVES=$(grep -c "status: hold" "$WORKSPACE/reconciliation/move-clearance.yaml" || echo "0")
fi
if [[ -f "$WORKSPACE/reconciliation/variance-report.yaml" ]]; then
  VARIANCE_COUNT=$(grep -c "^  - sku:" "$WORKSPACE/reconciliation/variance-report.yaml" || echo "0")
fi

# Velocity analysis summary
TOP_SKUS=""
if [[ -f "$WORKSPACE/analysis/velocity-scores.yaml" ]]; then
  TOP_SKUS=$(grep -A3 "tier: A" "$WORKSPACE/analysis/velocity-scores.yaml" | \
    grep "sku:" | head -5 | awk '{print "  - " $2}')
fi

# ── Write dashboard.md ───────────────────────────────────────────────────────

cat > "$OUTPUT_DIR/dashboard.md" << DASHBOARD
# Warehouse Optimization Dashboard
**Generated:** $DATE_HUMAN | **Pipeline run:** $TIMESTAMP

---

## Executive Summary

- **Pick time reduction:** ${PICK_REDUCTION}% (${PICK_BEFORE}s → ${PICK_AFTER}s per pick)
- **Total moves planned:** ${TOTAL_MOVES} SKUs across ${DURATION_DAYS} execution days
- **Estimated annual labor savings:** \$${ANNUAL_SAVINGS}
- **ROI payback period:** ${PAYBACK} months (move cost: \$${MOVE_COST})
- **Optimization score:** ${OPT_SCORE}/100

---

## Pick Pattern Analysis

### Top Velocity SKUs (A-tier)
\`\`\`
${TOP_SKUS:-  (Run weekly-analysis to populate)}
\`\`\`

### Zone Utilization Heat Map
\`\`\`
Pack Stations
     ↓
[  G  ] ████████████████░░░░  ~80%  ← Golden Zone (high velocity)
[  A  ] ██████████████░░░░░░  ~72%  ← Near Pack
[  B  ] ███████████░░░░░░░░░  ~55%  ← Mid-Left
[  C  ] ████████████░░░░░░░░  ~60%  ← Mid-Right
[  D  ] ████░░░░░░░░░░░░░░░░  ~20%  ← Far Zone
[  E  ] ██░░░░░░░░░░░░░░░░░░  ~10%  ← Bulk/Oversize
[  F  ] ████████░░░░░░░░░░░░  ~40%  ← Cold Storage
[  H  ] ███░░░░░░░░░░░░░░░░░  ~15%  ← Hazmat
\`\`\`

---

## Slotting Changes

| Metric | Value |
|---|---|
| Total moves | ${TOTAL_MOVES} |
| Optimization score | ${OPT_SCORE}/100 |
| Estimated duration | ${DURATION_DAYS} days |
| Forklift hours required | ${FORKLIFT_HRS} |
| Picker hours required | ${PICKER_HRS} |

---

## Efficiency Metrics

| KPI | Before | After | Change |
|---|---|---|---|
| Mean pick time (seconds) | ${PICK_BEFORE} | ${PICK_AFTER} | -${PICK_REDUCTION}% |
| Annual labor savings | — | — | \$${ANNUAL_SAVINGS} |
| Move execution cost | — | — | \$${MOVE_COST} |
| ROI payback | — | — | ${PAYBACK} months |

---

## Cycle Count Status

| Metric | Value |
|---|---|
| SKUs with variances | ${VARIANCE_COUNT} |
| Moves cleared for execution | ${CLEARED_MOVES} |
| Moves on hold (pending count) | ${HOLD_MOVES} |

---

## Move Schedule

\`\`\`
Week 1
Mon  ░░░░░░░░░░░░░░░░░░░░░░░░  (planning)
Tue  ░░░░░░░░░░░░░░░░░░░░░░░░  (planning)
Wed  ░░░░░░░░░░░░░░░░░░░░░░░░  (planning)
Thu  ░░░░░░░░░░░░░░░░░░░░░░░░  (cycle counts)
Fri  ░░░░░░░░░░░░░░░░░░░░░░░░  (cycle counts)
Sat  ░░░░░░░░░░░░░░░░░░░░░░░░  (prep / label print)
Sun  ████████░░░░░░░░░░░░░░░░  02:00-06:00 → Zone G + A moves (BLOCK-001)

Week 2
Mon  ████░░░░░░░░░░░░░░░░░░░░  02:00-05:00 → Zone B moves (BLOCK-002)
Tue  ████░░░░░░░░░░░░░░░░░░░░  02:00-05:00 → Zone C moves (BLOCK-003)
Wed  ████░░░░░░░░░░░░░░░░░░░░  02:00-05:00 → Zone D moves (BLOCK-004)
\`\`\`

---

## Next Actions

1. **Warehouse manager**: Review and approve physical move plan at \`workspace/move-plan.yaml\`
2. **Operations**: Confirm labor availability for move windows above
3. **Inventory team**: Resolve ${HOLD_MOVES} moves on hold (cycle count discrepancies)
4. **IT**: Update WMS location records after each move block completes
5. **Follow-up**: Re-run \`weekly-analysis\` 4 weeks post-optimization to measure actual improvement vs. simulation

---
*Generated by AO Warehouse Optimizer Pipeline*
DASHBOARD

echo "  Written: output/dashboard.md"

# ── Write dashboard.json ─────────────────────────────────────────────────────

cat > "$OUTPUT_DIR/dashboard.json" << JSON
{
  "generated_at": "$TIMESTAMP",
  "pipeline": "warehouse-optimizer",
  "summary": {
    "pick_time_before_seconds": "$PICK_BEFORE",
    "pick_time_after_seconds": "$PICK_AFTER",
    "pick_time_reduction_pct": "$PICK_REDUCTION",
    "total_moves": "$TOTAL_MOVES",
    "optimization_score": "$OPT_SCORE",
    "forklift_hours": "$FORKLIFT_HRS",
    "picker_hours": "$PICKER_HRS",
    "execution_days": "$DURATION_DAYS"
  },
  "roi": {
    "move_cost_usd": "$MOVE_COST",
    "annual_labor_savings_usd": "$ANNUAL_SAVINGS",
    "payback_months": "$PAYBACK"
  },
  "inventory": {
    "variance_count": "$VARIANCE_COUNT",
    "moves_cleared": "$CLEARED_MOVES",
    "moves_on_hold": "$HOLD_MOVES"
  }
}
JSON

echo "  Written: output/dashboard.json"
echo ""
echo "=== Dashboard generation complete ==="
