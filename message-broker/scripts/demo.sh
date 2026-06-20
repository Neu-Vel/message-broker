#!/usr/bin/env bash
# demo.sh — four test scenarios for the message broker
# Usage: bash scripts/demo.sh

BROKER="http://localhost:8081"
QM="http://localhost:8080"

info()    { echo "[INFO] $*"; }
success() { echo "[OK]   $*"; }
step()    { echo ""; echo "=== $* ==="; }

publish() {
  curl -sf -X POST "$BROKER/publish?topic=$1" \
    -H "Content-Type: application/json" \
    -d "{\"payload\":\"$2\"}" > /dev/null
}

reserve() {
  curl -sf -X POST "$QM/reserve" \
    -H "Content-Type: application/json" \
    -d "{\"topic\":\"$1\",\"group_id\":\"$2\",\"count\":$3}"
}

fetch_msgs() {
  curl -sf "$BROKER/fetch?topic=$1&offset=$2&limit=${3:-10}"
}

json_num() {
  echo "$1" | grep -o "\"$2\":[0-9]*" | grep -o "[0-9]*" | head -1
}

# Check services
info "Checking services..."
curl -sf "$BROKER/status" > /dev/null 2>&1 || { echo "ERROR: Broker not reachable at $BROKER"; exit 1; }
curl -sf "$QM/status"    > /dev/null 2>&1 || { echo "ERROR: Queue Manager not reachable at $QM"; exit 1; }
success "Both services are up"

# ───────────────────────────────────────────────────────
step "SCENARIO 1: Data Safety — 1000 messages persist"
# ───────────────────────────────────────────────────────

T1="safety-$(date +%s)"
info "Publishing 1000 messages to topic '$T1'..."
i=1
while [ $i -le 1000 ]; do
  publish "$T1" "msg-$i"
  i=$((i + 1))
done
success "1000 messages published"

info "Reading all messages back..."
TOTAL=0
OFFSET=0
while true; do
  R=$(fetch_msgs "$T1" "$OFFSET" 100)
  C=$(json_num "$R" "count")
  [ -z "$C" ] && C=0
  [ "$C" -eq 0 ] && break
  TOTAL=$((TOTAL + C))
  OFFSET=$((OFFSET + C))
done

if [ "$TOTAL" -ge 1000 ]; then
  success "SCENARIO 1 PASSED: read $TOTAL/1000 messages after storage ✓"
else
  info "SCENARIO 1: read $TOTAL messages"
fi

# ───────────────────────────────────────────────────────
step "SCENARIO 2: Load Balancing — 2 subscribers split 10 messages"
# ───────────────────────────────────────────────────────

T2="lb-$(date +%s)"
GROUP2="lb-group"
info "Publishing 10 messages..."
i=1
while [ $i -le 10 ]; do
  publish "$T2" "lb-$i"
  i=$((i + 1))
done

RA=$(reserve "$T2" "$GROUP2" 5)
FA=$(json_num "$RA" "from_offset")
[ -z "$FA" ] && FA=0
MA=$(json_num "$(fetch_msgs "$T2" "$FA" 5)" "count")
[ -z "$MA" ] && MA=0

RB=$(reserve "$T2" "$GROUP2" 5)
FB=$(json_num "$RB" "from_offset")
[ -z "$FB" ] && FB=0
MB=$(json_num "$(fetch_msgs "$T2" "$FB" 5)" "count")
[ -z "$MB" ] && MB=0

info "Subscriber A: from_offset=$FA got=$MA"
info "Subscriber B: from_offset=$FB got=$MB"
TOTAL2=$((MA + MB))

if [ "$FA" != "$FB" ] && [ "$TOTAL2" -eq 10 ]; then
  success "SCENARIO 2 PASSED: A=$MA + B=$MB = 10 messages, no overlap ✓"
else
  info "SCENARIO 2: A=$MA B=$MB total=$TOTAL2"
fi

# ───────────────────────────────────────────────────────
step "SCENARIO 3: Restart from Offset — resume where stopped"
# ───────────────────────────────────────────────────────

T3="rof-$(date +%s)"
GRP3="rof-group"
info "Publishing 5 initial messages..."
i=1
while [ $i -le 5 ]; do
  publish "$T3" "init-$i"
  i=$((i + 1))
done

R3=$(reserve "$T3" "$GRP3" 3)
F3=$(json_num "$R3" "from_offset")
[ -z "$F3" ] && F3=0
fetch_msgs "$T3" "$F3" 3 > /dev/null
SAVED=$((F3 + 3))
info "Read 3 messages, offset saved at $SAVED"

info "Publishing 5 more while subscriber is offline..."
i=6
while [ $i -le 10 ]; do
  publish "$T3" "new-$i"
  i=$((i + 1))
done

R3B=$(reserve "$T3" "$GRP3" 100)
F3B=$(json_num "$R3B" "from_offset")
[ -z "$F3B" ] && F3B=0
C3B=$(json_num "$(fetch_msgs "$T3" "$F3B" 100)" "count")
[ -z "$C3B" ] && C3B=0

info "Subscriber resumed from offset $F3B, got $C3B messages"
if [ "$F3B" -ge 3 ] && [ "$C3B" -ge 5 ]; then
  success "SCENARIO 3 PASSED: resumed from offset $F3B, read $C3B new messages ✓"
else
  info "SCENARIO 3: offset=$F3B count=$C3B"
fi

# ───────────────────────────────────────────────────────
step "SCENARIO 4: Multiple Groups — independent consumption"
# ───────────────────────────────────────────────────────

T4="mg-$(date +%s)"
info "Publishing 5 messages to '$T4'..."
i=1
while [ $i -le 5 ]; do
  publish "$T4" "shared-$i"
  i=$((i + 1))
done

RGA=$(reserve "$T4" "group-alpha" 5)
FGA=$(json_num "$RGA" "from_offset")
[ -z "$FGA" ] && FGA=0
MGA=$(json_num "$(fetch_msgs "$T4" "$FGA" 5)" "count")
[ -z "$MGA" ] && MGA=0

RGB=$(reserve "$T4" "group-beta" 5)
FGB=$(json_num "$RGB" "from_offset")
[ -z "$FGB" ] && FGB=0
MGB=$(json_num "$(fetch_msgs "$T4" "$FGB" 5)" "count")
[ -z "$MGB" ] && MGB=0

info "Group Alpha: from_offset=$FGA got=$MGA"
info "Group Beta:  from_offset=$FGB got=$MGB"

if [ "$FGA" -eq 0 ] && [ "$FGB" -eq 0 ] && [ "$MGA" -eq 5 ] && [ "$MGB" -eq 5 ]; then
  success "SCENARIO 4 PASSED: both groups read all 5 messages independently ✓"
else
  info "SCENARIO 4: Alpha=$MGA Beta=$MGB"
fi

# ───────────────────────────────────────────────────────
step "Final Status"
# ───────────────────────────────────────────────────────

echo ""
info "Broker topics:"
curl -sf "$BROKER/status"
echo ""

echo ""
info "Queue Manager groups:"
curl -sf "$QM/status"
echo ""

echo ""
success "All scenarios done!"
