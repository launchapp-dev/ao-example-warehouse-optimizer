# Warehouse Slotting & Operations Pipeline

## What This Project Does

This AO workflow optimizes warehouse product placement (slotting) to reduce picker travel time,
improve throughput, and lower labor costs. It analyzes historical order data to find which products
should be placed where, then plans, validates, and measures the physical changes.

## Key Directories

```
input/          Raw input data (order history, inventory snapshot, warehouse layout)
workspace/      Runtime working directory — all agents write here during a run
  normalized/   Ingested and normalized input files
  analysis/     Pattern analysis outputs (velocity scores, affinity pairs, heat maps)
  simulation/   Discrete-event simulation results (before/ and after/ subdirectories)
  reconciliation/ Cycle count findings and move clearance status
output/         Final deliverables — dashboard.md and dashboard.json
config/         Static configuration — zone layout, slotting rules, KPI thresholds
scripts/        Shell scripts for command phases
```

## Agent Responsibilities

- **pattern-analyst** (Haiku) — Reads from `workspace/normalized/`, writes to `workspace/analysis/`
- **slotting-optimizer** (Sonnet) — Reads `workspace/analysis/` + `config/`, writes `workspace/slotting-plan.yaml`
- **move-planner** (Sonnet) — Reads `workspace/slotting-plan.yaml` + `config/`, writes `workspace/move-plan.yaml`
- **efficiency-measurer** (Haiku) — Reads `workspace/simulation/`, writes `workspace/efficiency-report.yaml`
- **reconciler** (Opus) — Makes decisions; reads/writes `workspace/reconciliation/`, writes nothing in decision phases
- **dashboard-reporter** (Haiku) — Reads all `workspace/` outputs, writes `output/dashboard.md` and `output/dashboard.json`

## Data Contracts

### velocity-scores.yaml (workspace/analysis/)
```yaml
- sku: "SKU-001"
  daily_avg: 12.4
  daily_peak: 28
  frequency_pct: 94.5
  tier: "A"
```

### slotting-plan.yaml (workspace/)
```yaml
generated_at: "2026-03-30T06:00:00Z"
total_moves: 87
optimization_score: 78
summary:
  velocity_compliance_pct: 92.3
  affinity_pairs_colocated: 14
  ergonomic_violations_resolved: 6
assignments:
  - sku: "SKU-001"
    current_location: "D-04-02-3"
    proposed_location: "G-01-01-2"
    reason: "A-tier velocity, moved to golden zone near Pack Station 1"
    priority: immediate
```

### move-plan.yaml (workspace/)
```yaml
generated_at: "2026-03-30T08:00:00Z"
total_moves: 87
estimated_forklift_hours: 4.5
estimated_picker_hours: 12.0
estimated_duration_days: 2
move_blocks:
  - block_id: "BLOCK-001"
    zone: "G"
    scheduled_window: "Sunday 02:00-06:00"
    moves:
      - sku: "SKU-001"
        from: "D-04-02-3"
        to: "G-01-01-2"
        staging_required: false
        notes: ""
```

### efficiency-report.yaml (workspace/)
```yaml
pick_time:
  before_mean_seconds: 45.2
  after_mean_seconds: 36.8
  reduction_pct: 18.6
travel_distance:
  before_meters_per_order: 142.3
  after_meters_per_order: 108.7
  reduction_pct: 23.6
throughput:
  before_orders_per_hour: 38.2
  after_orders_per_hour: 47.1
  improvement_pct: 23.3
roi:
  move_cost_total: 4250.00
  annual_labor_savings: 28400.00
  payback_months: 1.8
```

## Configuration Files

### config/zone-layout.yaml
- Zone definitions (A–H plus Golden zone G)
- Slot counts per zone per rack level
- Storage type per zone (ambient/cold/freezer/hazmat)
- Staging lane locations
- Shift schedule (windows when moves can be executed)

### config/slotting-rules.yaml
- Weight limits per rack level (level 1: floor, level 4: top)
- Temperature zone compatibility matrix
- Hazmat separation requirements
- Fragile item placement rules
- Monthly move budget (max moves per month)

### config/efficiency-thresholds.yaml
- Verdict thresholds for efficiency-decision
- Labor cost per hour, forklift cost per hour
- Working days per year
- Minimum improvement thresholds

## Running Workflows

```bash
# Full optimization (production use)
ao workflow run full-optimization

# Weekly monitoring (no moves, analysis only)
ao workflow run weekly-analysis

# Re-evaluate existing plan with new parameters
ao workflow run re-simulate
```

## Notes for Agents

- The `workspace/` directory is ephemeral — it is populated fresh on each run.
  Do not rely on outputs from a previous run being present.
- If `workspace/normalized/manifest.yaml` is missing, the ingest-data command phase
  failed. Check `ao errors list` for the script error.
- The reconciler agent appears in three phases with different responsibilities.
  Read the phase directive carefully — do not confuse slotting-review with efficiency-decision.
- All YAML output files must be valid YAML. Use `---` document separators only at
  the top of the file, not between list items.
