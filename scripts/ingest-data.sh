#!/usr/bin/env bash
# ingest-data.sh — Validate and normalize raw input files for the warehouse optimizer pipeline.
# Reads from input/, writes normalized files to workspace/normalized/.
# Produces workspace/normalized/manifest.yaml on success.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
INPUT_DIR="$PROJECT_ROOT/input"
WORKSPACE_DIR="$PROJECT_ROOT/workspace"
NORMALIZED_DIR="$WORKSPACE_DIR/normalized"

echo "=== Warehouse Data Ingest ==="
echo "Input: $INPUT_DIR"
echo "Output: $NORMALIZED_DIR"

# Create workspace directories
mkdir -p "$NORMALIZED_DIR"
mkdir -p "$WORKSPACE_DIR/analysis"
mkdir -p "$WORKSPACE_DIR/simulation/before"
mkdir -p "$WORKSPACE_DIR/simulation/after"
mkdir -p "$WORKSPACE_DIR/reconciliation"
mkdir -p "$PROJECT_ROOT/output"

ERRORS=0
FILES_PROCESSED=0

# ── Helper functions ──────────────────────────────────────────────────────────

check_file() {
  local path="$1"
  local label="$2"
  if [[ ! -f "$path" ]]; then
    echo "ERROR: Missing required file: $path ($label)"
    ERRORS=$((ERRORS + 1))
    return 1
  fi
  return 0
}

count_rows() {
  local file="$1"
  # Subtract 1 for header row
  local count=$(( $(wc -l < "$file") - 1 ))
  echo "$count"
}

# ── Validate required input files ─────────────────────────────────────────────

echo ""
echo "--- Validating input files ---"
check_file "$INPUT_DIR/order-history.csv" "order history" || true
check_file "$INPUT_DIR/inventory-snapshot.csv" "inventory snapshot" || true
check_file "$INPUT_DIR/warehouse-layout.csv" "warehouse layout" || true

if [[ $ERRORS -gt 0 ]]; then
  echo "FATAL: $ERRORS required input file(s) missing. Cannot proceed."
  exit 1
fi

# ── Process order-history.csv ─────────────────────────────────────────────────

echo ""
echo "--- Processing order-history.csv ---"
ORDER_RAW="$INPUT_DIR/order-history.csv"
ORDER_OUT="$NORMALIZED_DIR/order-history-normalized.csv"

# Validate header
EXPECTED_HEADER="order_id,order_date,order_time,sku,quantity,zone,aisle,slot,rack_level,pick_seconds"
ACTUAL_HEADER=$(head -1 "$ORDER_RAW")
if [[ "$ACTUAL_HEADER" != "$EXPECTED_HEADER" ]]; then
  echo "WARNING: order-history.csv header mismatch."
  echo "  Expected: $EXPECTED_HEADER"
  echo "  Got:      $ACTUAL_HEADER"
fi

# Deduplicate (keep first occurrence of each order_id+sku combination)
# and strip rows with empty order_id or sku
awk -F',' '
  NR == 1 { print; next }
  $1 != "" && $4 != "" {
    key = $1 "," $4
    if (!(key in seen)) {
      seen[key] = 1
      print
    }
  }
' "$ORDER_RAW" > "$ORDER_OUT"

ORDER_ROWS=$(count_rows "$ORDER_OUT")
ORIGINAL_ROWS=$(count_rows "$ORDER_RAW")
DUPES=$(( ORIGINAL_ROWS - ORDER_ROWS ))
echo "  Rows: $ORIGINAL_ROWS → $ORDER_ROWS (removed $DUPES duplicates)"
FILES_PROCESSED=$((FILES_PROCESSED + 1))

# ── Process inventory-snapshot.csv ────────────────────────────────────────────

echo ""
echo "--- Processing inventory-snapshot.csv ---"
INV_RAW="$INPUT_DIR/inventory-snapshot.csv"
INV_OUT="$NORMALIZED_DIR/inventory-snapshot-normalized.csv"

# Validate header
EXPECTED_INV_HEADER="sku,description,zone,aisle,slot,rack_level,quantity_on_hand,weight_kg,storage_type,is_fragile,is_hazmat"
ACTUAL_INV_HEADER=$(head -1 "$INV_RAW")
if [[ "$ACTUAL_INV_HEADER" != "$EXPECTED_INV_HEADER" ]]; then
  echo "WARNING: inventory-snapshot.csv header mismatch."
  echo "  Expected: $EXPECTED_INV_HEADER"
  echo "  Got:      $ACTUAL_INV_HEADER"
fi

# Remove rows with empty SKU, normalize storage_type to lowercase
awk -F',' 'BEGIN{OFS=","}
  NR == 1 { print; next }
  $1 != "" {
    $9 = tolower($9)
    print
  }
' "$INV_RAW" > "$INV_OUT"

INV_ROWS=$(count_rows "$INV_OUT")
echo "  SKUs: $INV_ROWS"
FILES_PROCESSED=$((FILES_PROCESSED + 1))

# ── Process warehouse-layout.csv ──────────────────────────────────────────────

echo ""
echo "--- Processing warehouse-layout.csv ---"
LAYOUT_RAW="$INPUT_DIR/warehouse-layout.csv"
LAYOUT_OUT="$NORMALIZED_DIR/warehouse-layout-normalized.csv"

cp "$LAYOUT_RAW" "$LAYOUT_OUT"
LAYOUT_ROWS=$(count_rows "$LAYOUT_OUT")
echo "  Slots: $LAYOUT_ROWS"
FILES_PROCESSED=$((FILES_PROCESSED + 1))

# ── Compute date range from order history ─────────────────────────────────────

EARLIEST_DATE=$(awk -F',' 'NR>1 && $2!="" {print $2}' "$ORDER_OUT" | sort | head -1)
LATEST_DATE=$(awk -F',' 'NR>1 && $2!="" {print $2}' "$ORDER_OUT" | sort | tail -1)
UNIQUE_SKUS=$(awk -F',' 'NR>1 {print $4}' "$ORDER_OUT" | sort -u | wc -l | tr -d ' ')
UNIQUE_ORDERS=$(awk -F',' 'NR>1 {print $1}' "$ORDER_OUT" | sort -u | wc -l | tr -d ' ')

echo ""
echo "--- Summary ---"
echo "  Order date range: $EARLIEST_DATE — $LATEST_DATE"
echo "  Unique orders: $UNIQUE_ORDERS"
echo "  Unique SKUs in order history: $UNIQUE_SKUS"
echo "  SKUs in inventory: $INV_ROWS"

# ── Write manifest ────────────────────────────────────────────────────────────

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

cat > "$NORMALIZED_DIR/manifest.yaml" << MANIFEST
generated_at: "$TIMESTAMP"
status: success
files_processed: $FILES_PROCESSED
inputs:
  order_history:
    source: input/order-history.csv
    normalized: workspace/normalized/order-history-normalized.csv
    rows: $ORDER_ROWS
    date_range:
      earliest: "$EARLIEST_DATE"
      latest: "$LATEST_DATE"
    unique_orders: $UNIQUE_ORDERS
    unique_skus: $UNIQUE_SKUS
  inventory_snapshot:
    source: input/inventory-snapshot.csv
    normalized: workspace/normalized/inventory-snapshot-normalized.csv
    rows: $INV_ROWS
  warehouse_layout:
    source: input/warehouse-layout.csv
    normalized: workspace/normalized/warehouse-layout-normalized.csv
    rows: $LAYOUT_ROWS
MANIFEST

echo ""
echo "=== Ingest complete. Manifest written to workspace/normalized/manifest.yaml ==="
