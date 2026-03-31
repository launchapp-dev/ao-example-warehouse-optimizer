# Warehouse Slotting & Operations Pipeline

An AO-powered warehouse optimization system that analyzes order pick patterns, designs optimal product placement, plans and validates physical moves, simulates efficiency gains, and generates operational dashboards — with a human approval gate before any stock is touched.

## Workflow Diagram

```
[ingest-data] ──► [analyze-patterns] ──► [optimize-slotting]
                                                 │
                                    ┌────────────▼─────────────┐
                                    │      slotting-review      │
                                    │   (reconciler, Opus)      │
                                    └────────────┬─────────────┘
                                         approve │   rework ──► optimize-slotting (max 3x)
                                                 ▼
                                          [plan-moves]
                                                 │
                                    ┌────────────▼─────────────┐
                                    │      move-approval        │
                                    │     (MANUAL GATE)         │
                                    └────────────┬─────────────┘
                                         approve │   reject ──► plan-moves
                                                 ▼
                                       [simulate-changes]
                                                 │
                                      [measure-efficiency]
                                                 │
                                    ┌────────────▼─────────────┐
                                    │    efficiency-decision    │
                                    │   (reconciler, Opus)      │
                                    └──┬──────────┬────────────┘
                            negative  │  marginal │  significant
                                      │           ▼              ▼
                        optimize-slotting   [reconcile-counts]──►┘
                                                 │
                                       [generate-dashboard]
```

## Quick Start

```bash
cd examples/warehouse-optimizer

# Start the daemon
ao daemon start --autonomous

# Run a full optimization cycle
ao workflow run full-optimization

# Or run the lightweight weekly analysis
ao workflow run weekly-analysis

# Watch live progress
ao daemon stream --pretty

# Check status
ao status
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **pattern-analyst** | claude-haiku-4-5 | Calculates velocity scores, affinity pairs, zone heat maps, trend detection |
| **slotting-optimizer** | claude-sonnet-4-6 | Multi-constraint placement optimization (velocity, affinity, ergonomics, capacity) |
| **move-planner** | claude-sonnet-4-6 | Sequences physical moves, resolves circular dependencies, assigns shift windows |
| **efficiency-measurer** | claude-haiku-4-5 | Before/after simulation comparison, ROI calculation, payback period |
| **reconciler** | claude-opus-4-6 | Slotting validation, efficiency verdicts, cycle count reconciliation |
| **dashboard-reporter** | claude-haiku-4-5 | Operational dashboards and executive summaries |

## Decision Contracts

### slotting-review (reconciler)
| Verdict | Meaning | Action |
|---|---|---|
| `approve` | All capacity, compatibility, and safety gates pass | Proceed to move planning |
| `rework` | One or more gates failed | Return to slotting-optimizer with specific feedback (max 3 attempts) |

### efficiency-decision (reconciler)
| Verdict | Threshold | Action |
|---|---|---|
| `significant` | >15% pick time reduction, payback <6 months | Proceed to reconciliation and execution |
| `marginal` | 5–15% reduction or payback 6–18 months | Proceed with caution flags |
| `negative` | <5% reduction or payback >18 months | Return to slotting-optimizer |

## Manual Approval Gate

**move-approval** requires a warehouse manager to review the physical move plan before any stock is touched. The manager checks:
- Move windows vs. scheduled shipments and pick waves
- Labor availability for estimated forklift/picker hours
- Staging lane availability
- A/B-tier SKU continuity during transition

```bash
# Approve
ao workflow resume --verdict approve --notes "Approved. Scheduling week of Jan 12."

# Reject and reroute to move-planner
ao workflow resume --verdict reject --notes "Conflict with Q4 peak wave. Reschedule for January."
```

## Workflows

| Workflow | Trigger | Description |
|---|---|---|
| `full-optimization` | Manual / monthly schedule | Complete end-to-end slotting overhaul |
| `weekly-analysis` | Every Monday 06:00 | Pick pattern drift monitoring, no moves |
| `re-simulate` | Manual | Re-evaluate existing plan after parameter changes |

## Schedules

| Schedule | Cron | Workflow |
|---|---|---|
| Weekly pattern analysis | `0 6 * * 1` (Mon 06:00) | weekly-analysis |
| Monthly optimization | `0 2 1 * *` (1st of month, 02:00) | full-optimization |

## AO Features Demonstrated

- **Command phases** — Data ingestion (`ingest-data.sh`), simulation (`simulate-changes.sh`), and dashboard generation (`generate-dashboard.sh`) as shell scripts
- **Multi-agent pipeline** — 6 agents with distinct roles and three model tiers (Haiku for speed, Sonnet for reasoning, Opus for high-stakes decisions)
- **Decision contracts** — `slotting-review` (approve/rework) and `efficiency-decision` (significant/marginal/negative) with structured JSON verdicts
- **Manual approval gate** — Warehouse manager must approve the physical move plan before execution
- **Rework loops** — Slotting plan loops back up to 3 times; negative efficiency loops to optimizer
- **Scheduled workflows** — Weekly pattern monitoring and monthly full optimization cycles
- **Output contracts** — Structured YAML outputs at every stage (slotting-plan.yaml, move-plan.yaml, efficiency-report.yaml)
- **Multi-workflow variants** — Three distinct pipelines for different operational needs

## Configuration

### config/zone-layout.yaml
Defines warehouse zones, dimensions, slot counts per rack level, storage type (ambient/cold/freezer/hazmat), golden zone designation, and staging lanes.

### config/slotting-rules.yaml
Placement constraints: weight limits per rack level, temperature zone compatibility, hazmat separation distances, fragile item rules, and monthly move budget.

### config/efficiency-thresholds.yaml
KPI targets and ROI parameters: pick time targets, significant/marginal/negative thresholds, labor cost per hour, forklift cost per hour, working days per year.

## Requirements

- AO daemon (`ao daemon start`)
- Node.js 18+ (for MCP servers)
- `@modelcontextprotocol/server-filesystem` (installed via npx)
- `@modelcontextprotocol/server-sequential-thinking` (installed via npx)
- No external API keys required — uses local filesystem only

## Sample Data

`input/` contains 30 days of synthetic warehouse data:
- `order-history.csv` — 5,000 order lines across 500 SKUs
- `inventory-snapshot.csv` — Current locations and quantities for all SKUs
- `warehouse-layout.csv` — Zone/aisle/slot definitions for a 10,000 sq ft warehouse

## Extending

- **Connect to WMS**: Replace `scripts/ingest-data.sh` with a WMS API call (add a custom MCP server for your WMS provider)
- **Real-time order feeds**: Update `schedules.yaml` to run `weekly-analysis` daily or hourly
- **Barcode scanner integration**: Add a phase that validates physical scan data against system records during `reconcile-counts`
- **Multi-site**: Parameterize `config/zone-layout.yaml` per site and run parallel workflows
