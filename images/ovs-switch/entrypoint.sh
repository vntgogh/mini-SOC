#!/bin/sh
# Start the Open vSwitch daemons and build the bridge described by the
# OVS_* environment variables, then stay in the foreground on ovs-vswitchd.
set -eu

RUN=/var/run/openvswitch
DB=/etc/openvswitch/conf.db
SCHEMA=/usr/share/openvswitch/vswitch.ovsschema

log() { echo "[ovs-entrypoint] $*"; }

# --- ovsdb-server -----------------------------------------------------------
[ -f "$DB" ] || ovsdb-tool create "$DB" "$SCHEMA"
ovsdb-server "$DB" \
    --remote=punix:$RUN/db.sock \
    --remote=db:Open_vSwitch,Open_vSwitch,manager_options \
    --pidfile=$RUN/ovsdb-server.pid \
    --log-file=/var/log/openvswitch/ovsdb-server.log \
    --detach
ovs-vsctl --no-wait init

# --- ovs-vswitchd (kept as our child so the container lives/dies with it) ---
ovs-vswitchd unix:$RUN/db.sock \
    --pidfile=$RUN/ovs-vswitchd.pid \
    --log-file=/var/log/openvswitch/ovs-vswitchd.log &
VSWITCHD_PID=$!

stop() {
    log "stopping"
    ovs-appctl -t ovs-vswitchd exit 2>/dev/null || kill "$VSWITCHD_PID" 2>/dev/null || true
    ovs-appctl -t ovsdb-server exit 2>/dev/null || true
    exit 0
}
trap stop TERM INT

# --- wait for the data-plane interfaces created by containerlab --------------
# containerlab exports CLAB_INTFS = number of links attached to this node
# (eth0, the management interface, is not counted).
list_data_intfs() {
    if [ -n "$OVS_PORTS" ]; then
        echo "$OVS_PORTS" | tr ',' ' '
    else
        ls /sys/class/net | grep -vE '^(lo|eth0|ovs-.*|ovs-netdev|'"$OVS_BRIDGE"')$' || true
    fi
}
expected=${CLAB_INTFS:-0}
log "waiting for $expected data interface(s)"
i=0
while :; do
    n=0
    for itf in $(list_data_intfs); do [ -e "/sys/class/net/$itf" ] && n=$((n + 1)); done
    [ "$n" -ge "$expected" ] && break
    i=$((i + 1))
    [ "$i" -ge 120 ] && { log "timeout: only $n/$expected interfaces present"; break; }
    sleep 1
done

# --- bridge ------------------------------------------------------------------
log "creating bridge $OVS_BRIDGE (datapath=$OVS_DATAPATH)"
ovs-vsctl --may-exist add-br "$OVS_BRIDGE" -- set bridge "$OVS_BRIDGE" datapath_type="$OVS_DATAPATH"
ovs-vsctl set bridge "$OVS_BRIDGE" fail_mode="$OVS_FAIL_MODE"
[ -n "$OVS_HWADDR" ]    && ovs-vsctl set bridge "$OVS_BRIDGE" other-config:hwaddr="$OVS_HWADDR"
[ -n "$OVS_DPID" ]      && ovs-vsctl set bridge "$OVS_BRIDGE" other-config:datapath-id="$OVS_DPID"
[ -n "$OVS_PROTOCOLS" ] && ovs-vsctl set bridge "$OVS_BRIDGE" protocols="$OVS_PROTOCOLS"

ofport=1
for itf in $(list_data_intfs); do
    [ -e "/sys/class/net/$itf" ] || { log "skipping missing interface $itf"; continue; }
    ip link set dev "$itf" up
    # Port pN gets OpenFlow port number N when possible, otherwise sequential.
    num=$(echo "$itf" | sed -n 's/^[a-z]*\([0-9][0-9]*\)$/\1/p')
    [ -n "$num" ] || num=$ofport
    log "adding port $itf (ofport $num)"
    ovs-vsctl --may-exist add-port "$OVS_BRIDGE" "$itf" -- set interface "$itf" ofport_request="$num"
    ofport=$((ofport + 1))
done
ip link set dev "$OVS_BRIDGE" up

[ -n "$OVS_CONTROLLER" ] && ovs-vsctl set-controller "$OVS_BRIDGE" $(echo "$OVS_CONTROLLER" | tr ',' ' ')

# --- static flows (no OpenFlow controller needed) -----------------------------
# In secure mode the switch forwards nothing on its own, so we install the
# flow table ourselves. If OVS_FLOWS_FILE exists it is loaded as-is
# (ovs-ofctl add-flows syntax), otherwise a single default flow makes the
# bridge behave as a normal learning switch. Higher-priority rules (drops,
# anti-spoofing, ...) can be added on top at runtime with ovs-ofctl add-flow.
if [ -n "$OVS_FLOWS_FILE" ] && [ -f "$OVS_FLOWS_FILE" ]; then
    log "loading flows from $OVS_FLOWS_FILE"
    ovs-ofctl add-flows "$OVS_BRIDGE" "$OVS_FLOWS_FILE"
else
    [ -n "$OVS_FLOWS_FILE" ] && log "flows file $OVS_FLOWS_FILE not found, using default flow"
    log "installing default flow: $OVS_DEFAULT_FLOW"
    ovs-ofctl add-flow "$OVS_BRIDGE" "$OVS_DEFAULT_FLOW"
fi

ovs-vsctl show
ovs-ofctl dump-flows "$OVS_BRIDGE" --no-stats
log "ready"
wait "$VSWITCHD_PID"
