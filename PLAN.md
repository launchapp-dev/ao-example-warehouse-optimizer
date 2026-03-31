# Warehouse Slotting & Operations Pipeline — Plan

## Overview

An AO-powered warehouse optimization system that analyzes order pick patterns, calculates optimal product placement by velocity and affinity, generates slotting move plans, simulates layout changes, and measures pick efficiency improvements. Demonstrates command phases for data analysis scripts, multi-agent collaboration, decision contracts with rework loops, manual approval gates for warehouse managers, and scheduled optimization cycles.

## Agents

| Agent | Model | Role |
|---|---|---|
| **pattern-analyst** | claude-haiku-4-5 | High-speed analysis of order pick data — calculates velocity scores, product affinity clusters, and zone heat maps |
| **slotting-optimizer** | claude-sonnet-4-6 | Designs optimal product placement strategies using velocity, affinity, ergonomics, and zone capacity constraints |
| **move-planner** | claude-sonnet-4-6 | Converts slotting recommendations into sequenced physical move plans that minimize disruption to live operations |
| **efficiency-measurer** | claude-haiku-4-5 | Runs before/after simulation to quantify pick time savings, travel distance reduction, and throughput improvement |
| **reconciler** | claude-opus-4-6 | High-stakes cycle count reconciliation — resolves inventory discrepancies, flags shrinkage, approves final move execution |
| **dashboard-reporter** | claude-haiku-4-5 | Compiles metrics, charts, and KPIs into operational dashboards and executive summaries |

## Phase Pipeline

```
[ingest-data] → [analyze-patterns] → [optimize-slotting] → [slotting-review]
                                                                  │
                                              ┌───────────────────┤
                                              │                   │
                                          rework →          approve ↓
                                     optimize-slotting    [plan-moves]
                                                               │
                                                          [move-approval] (manual)
                                                               │
                                              ┌────────────────┤
                                              │                │
                                          reject →        approve ↓
                                        plan-moves      [simulate-changes]
                                                               │
                                                        [measure-efficiency]
                                                               │
                                                        [efficiency-decision]
                                                               │
                                              ┌────────────────┼────────────────┐
                                              │                │                │
                                          negative →      marginal →      significant ↓
                                     optimize-slotting  [reconcile-counts] [reconcile-counts]
                                                               │
                                                        [generate-dashboard]
```

### Phase Descriptions

1. **ingest-data** (command) — Shell script that validates and normalizes raw order history CSVs, inventory snapshots, and warehouse layout files from `input/` into `workspace/normalized/`. Checks file formats, deduplicates, and produces a manifest.

2. **analyze-patterns** (agent: pattern-analyst) — Reads normalized order data and calculates: product velocity scores (picks/day), product affinity pairs (frequently picked together), zone heat maps (picks per zone per hour), and seasonal trend indicators. Writes structured analysis to `workspace/analysis/`.

3. **optimize-slotting** (agent: slotting-optimizer) — Uses sequential-thinking to design optimal product placement. Considers velocity (fast movers near pack stations), affinity (co-picked items in adjacent slots), ergonomics (heavy items at waist height), and zone capacity. Reads zone config from `config/zone-layout.yaml` and constraints from `config/slotting-rules.yaml`. Writes recommended slotting plan to `workspace/slotting-plan.yaml`.

4. **slotting-review** (agent: reconciler) — Decision phase. Reviews the slotting plan for feasibility: validates zone capacity isn't exceeded, checks that no product is assigned to incompatible storage (e.g., cold items in ambient zones), verifies move count is within operational budget. Verdict: `approve` | `rework` (with specific feedback).

5. **plan-moves** (agent: move-planner) — Converts the approved slotting plan into a sequenced move schedule. Groups moves by zone, schedules around shift changes, identifies temporary staging locations, calculates forklift hours, and estimates disruption windows. Writes move plan to `workspace/move-plan.yaml`.

6. **move-approval** (manual) — Warehouse manager reviews the move plan. Checks timing against upcoming shipments, verifies labor availability, confirms staging locations. Can approve or reject with notes.

7. **simulate-changes** (command) — Script that runs a discrete-event simulation of pick operations under the proposed layout. Uses historical order patterns to model picker travel paths, queue times, and throughput under both current and proposed layouts. Writes simulation results to `workspace/simulation/`.

8. **measure-efficiency** (agent: efficiency-measurer) — Compares simulation results: calculates pick time reduction %, travel distance savings, throughput improvement, and ROI estimate. Writes efficiency report to `workspace/efficiency-report.yaml`.

9. **efficiency-decision** (agent: reconciler) — Decision phase. Evaluates whether the optimization delivers meaningful improvement. Verdict: `significant` (>15% pick time reduction) | `marginal` (5-15%, proceed with caution) | `negative` (<5% or regression, rework slotting).

10. **reconcile-counts** (agent: reconciler) — Cycle count reconciliation before executing moves. Cross-references current inventory counts against system records, flags discrepancies, identifies potential shrinkage, and generates variance report. Writes to `workspace/reconciliation/`.

11. **generate-dashboard** (command) — Script that compiles all metrics into an operational dashboard: pick pattern heat maps, slotting efficiency scores, move schedule timeline, before/after comparisons, and executive summary. Writes to `output/dashboard.md` and `output/dashboard.json`.

## Workflows

### Primary: `full-optimization`
Complete end-to-end warehouse optimization cycle. Used for monthly or quarterly slotting overhauls.

### Scheduled: `weekly-analysis`
Lightweight weekly run: ingest-data → analyze-patterns → generate-dashboard. Monitors drift in pick patterns and flags when a full optimization is warranted.

### Alternative: `re-simulate`
Skip analysis and slotting — jump straight to simulation with an existing slotting plan: simulate-changes → measure-efficiency → efficiency-decision → reconcile-counts → generate-dashboard. Used to re-evaluate plans after parameter changes.

## Schedule

```yaml
schedules:
  - id: weekly-pattern-analysis
    cron: "0 6 * * 1"          # Every Monday at 6 AM
    workflow_ref: weekly-analysis
    enabled: true
  - id: monthly-optimization
    cron: "0 2 1 * *"          # First of each month at 2 AM
    workflow_ref: full-optimization
    enabled: true
```

## MCP Servers

- **filesystem** — Read/write all project files (order data, configs, plans, reports)
- **sequential-thinking** — Structured reasoning for slotting optimization (multi-constraint balancing) and reconciliation decisions

## Supporting Files

```
examples/warehouse-optimizer/
├── PLAN.md
├── CLAUDE.md
├── README.md
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   ├── mcp-servers.yaml
│   └── schedules.yaml
├── config/
│   ├── zone-layout.yaml          # Warehouse zones, dimensions, slot counts, storage types
│   ├── slotting-rules.yaml       # Constraints: weight limits, temp zones, hazmat separation
│   └── efficiency-thresholds.yaml # KPI targets: pick time, travel distance, throughput
├── scripts/
│   ├── ingest-data.sh            # Normalize and validate input data
│   ├── simulate-changes.sh       # Run discrete-event pick simulation
│   └── generate-dashboard.sh     # Compile metrics into dashboard
├── input/
│   ├── order-history.csv         # 30 days of order pick data (sample)
│   ├── inventory-snapshot.csv    # Current product locations and quantities
│   └── warehouse-layout.csv      # Zone/aisle/slot definitions
├── workspace/                    # Runtime working directory
│   ├── normalized/
│   ├── analysis/
│   ├── simulation/
│   └── reconciliation/
└── output/
    ├── dashboard.md
    └── dashboard.json
```

## AO Features Demonstrated

- **Command phases** — Data ingestion, simulation, and dashboard generation as shell scripts
- **Multi-agent pipeline** — 6 agents with distinct roles and model tiers (Haiku for speed, Sonnet for reasoning, Opus for high-stakes decisions)
- **Decision contracts** — Slotting review (approve/rework), efficiency decision (significant/marginal/negative)
- **Manual approval gates** — Warehouse manager must approve physical move plans before execution
- **Rework loops** — Slotting plan can be sent back for redesign; negative efficiency loops back to optimizer
- **Scheduled workflows** — Weekly pattern monitoring and monthly full optimization cycles
- **Output contracts** — Structured YAML outputs for slotting plans, move plans, and efficiency reports
- **Multi-workflow variants** — Full optimization, weekly analysis, and re-simulation paths

## Design Decisions

- **Opus for reconciler only**: Cycle count reconciliation and efficiency verdicts are high-stakes (financial impact of inventory errors, commitment of labor resources). Opus provides the judgment needed for these decisions. Pattern analysis and dashboards are high-volume commodity work suited to Haiku.
- **Sonnet for optimizer and move planner**: These require multi-constraint reasoning (velocity vs. affinity vs. ergonomics vs. capacity) but run frequently enough that Opus would be cost-prohibitive.
- **Manual gate on move-approval, not slotting-review**: The slotting plan is abstract — the move plan is the commitment to physical labor and operational disruption. That's where human judgment matters most.
- **Three-tier efficiency verdict**: Simple pass/fail doesn't capture the common "marginal improvement" case. Marginal results proceed but with caution (smaller batch sizes, phased rollout). Negative results loop back to redesign.
- **Separate simulation command phase**: Simulation is deterministic computation — no LLM reasoning needed. Running it as a script is faster, cheaper, and more reproducible.
- **Weekly analysis without optimization**: Monitoring pick pattern drift is low-cost and catches degradation early. Full optimization is expensive (labor, disruption) so it runs monthly or on-demand.

## README Outline

1. Title + one-line description
2. ASCII workflow diagram (from above)
3. Quick start (cd, ao daemon start, ao workflow run full-optimization)
4. Agents table
5. Decision contracts (slotting-review verdicts, efficiency-decision verdicts)
6. Manual gates (move-approval)
7. Scheduled workflows (weekly + monthly)
8. Configuration guide (zone-layout, slotting-rules, efficiency-thresholds)
9. Sample data description
10. Extending (connecting to WMS, real order feeds, barcode scanners)
