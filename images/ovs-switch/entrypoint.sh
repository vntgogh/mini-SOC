#!/bin/sh
set -eu

PORTS=$(echo "$OVS_PORTS" | tr ',' ' ')

# 1. Initialiser la base de données OVS
[ -f /etc/openvswitch/conf.db ] || ovsdb-tool create /etc/openvswitch/conf.db /usr/share/openvswitch/vswitch.ovsschema

# 2. Démarrer les démons OVS

# Database
ovsdb-server --remote=punix:/var/run/openvswitch/db.sock --pidfile --detach --log-file
ovs-vsctl --no-wait init
# Commutation
ovs-vswitchd --pidfile --detach --log-file

# 3. Attendre que Containerlab branche les interfaces
for port in $PORTS; do
    while [ ! -e "/sys/class/net/$port" ]; do
        sleep 1
    done
done

# 4. Créer le bridge en mode userspace (netdev) et appliquer sa config
ovs-vsctl --may-exist add-br "$OVS_BRIDGE" -- set bridge "$OVS_BRIDGE" datapath_type="$OVS_DATAPATH"
ovs-vsctl set bridge "$OVS_BRIDGE" fail_mode="$OVS_FAIL_MODE"
[ -n "$OVS_HWADDR" ]    && ovs-vsctl set bridge "$OVS_BRIDGE" other-config:hwaddr="$OVS_HWADDR"
[ -n "$OVS_DPID" ]      && ovs-vsctl set bridge "$OVS_BRIDGE" other-config:datapath-id="$OVS_DPID"
[ -n "$OVS_PROTOCOLS" ] && ovs-vsctl set bridge "$OVS_BRIDGE" protocols="$OVS_PROTOCOLS"

# 5. Activer et attacher chaque port avec son numéro OpenFlow (p1 -> 1, p2 -> 2...)
for port in $PORTS; do
    ip link set "$port" up
    num="${port#p}"
    ovs-vsctl --may-exist add-port "$OVS_BRIDGE" "$port" -- set interface "$port" ofport_request="$num"
done
ip link set "$OVS_BRIDGE" up

# 6. Charger les règles statiques OpenFlow (.flows)
ovs-ofctl add-flows "$OVS_BRIDGE" "$OVS_FLOWS_FILE"

<<<<<<< HEAD
# 7. Configurer les VLANs sur les ports
ovs-vsctl set port p1 tag=10
ovs-vsctl set port p2 tag=10
ovs-vsctl set port p3 tag=10
ovs-vsctl set port p4 tag=10
ovs-vsctl set port p5 tag=20
ovs-vsctl set port p6 tag=20
ovs-vsctl set port p7 tag=20
ovs-vsctl set port p8 tag=20
ovs-vsctl set port p10 trunks=10,20

# 8. Maintenir le conteneur actif sur les logs OVS
=======
# 7. Maintenir le conteneur actif sur les logs OVS
>>>>>>> e4a258e160869ca8f130a1c46416250e416a1a2b
echo "=== $OVS_BRIDGE prêt (datapath: $OVS_DATAPATH) ==="
ovs-vsctl show
ovs-ofctl dump-flows "$OVS_BRIDGE" --no-stats

exec tail -f /var/log/openvswitch/ovs-vswitchd.log
