#!/usr/bin/env bash
# run.sh — builds and runs all three services locally (no Docker required)
# Requires: Go 1.21+

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

RED='\033[0;31m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'
info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC} $*"; }

cleanup() {
  info "Stopping services..."
  kill "$QM_PID" "$BROKER_PID" 2>/dev/null || true
  wait 2>/dev/null || true
  success "Services stopped"
}
trap cleanup EXIT INT TERM

mkdir -p "$ROOT/data-qm" "$ROOT/data-broker/topics"

info "Building services..."
go build -o "$ROOT/bin/qm"      ./queue-manager/
go build -o "$ROOT/bin/broker"  ./broker/
go build -o "$ROOT/bin/publisher"   ./examples/publisher/
go build -o "$ROOT/bin/subscriber"  ./examples/subscriber/
success "Build complete"

info "Starting Queue Manager on :8080..."
cd "$ROOT/data-qm"
QM_PORT=8080 "$ROOT/bin/qm" &
QM_PID=$!
cd "$ROOT"

sleep 1

info "Starting Broker on :8081..."
cd "$ROOT/data-broker"
BROKER_PORT=8081 "$ROOT/bin/broker" &
BROKER_PID=$!
cd "$ROOT"

sleep 1
success "All services running. Press Ctrl+C to stop."
info "  Queue Manager : http://localhost:8080/status"
info "  Broker        : http://localhost:8081/status"
info ""
info "Run a test publisher: ./bin/publisher -count=100 -topic=events"
info "Run a subscriber:     ./bin/subscriber -group=group-a -topic=events"
info "Run all demo tests:   bash scripts/demo.sh"

wait
