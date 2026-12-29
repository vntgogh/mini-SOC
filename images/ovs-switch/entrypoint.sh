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

# 6bis. (optionnel) Miroir de ports SPAN vers une sonde IDS passive.
# Fonctionnalité native d'Open vSwitch : on copie le trafic (RX + TX) des ports
# surveillés vers un port de sortie dédié, sur lequel est branchée l'IDS.
#   OVS_MIRROR_SRC_PORTS : ports surveillés, ex. "p1,p2,p3,p4"
#   OVS_MIRROR_DST_PORT  : port de sortie du miroir, ex. "p5"
if [ -n "$OVS_MIRROR_DST_PORT" ] && [ -n "$OVS_MIRROR_SRC_PORTS" ]; then
    set --
    srcids=""
    for p in $(echo "$OVS_MIRROR_SRC_PORTS" | tr ',' ' '); do
        set -- "$@" -- --id=@"$p" get Port "$p"
        srcids="${srcids:+$srcids,}@$p"
    done
    set -- "$@" -- --id=@mirror_out get Port "$OVS_MIRROR_DST_PORT"
    set -- "$@" -- --id=@mirror0 create Mirror name=ids-span select-src-port="$srcids" select-dst-port="$srcids" output-port=@mirror_out
    set -- "$@" -- set Bridge "$OVS_BRIDGE" mirrors=@mirror0
    ovs-vsctl "$@"
    echo "Miroir SPAN configuré : [$OVS_MIRROR_SRC_PORTS] (RX+TX) -> $OVS_MIRROR_DST_PORT"
fi

# NB : le serveur SSH (canal de la réponse active Wazuh, isolation d'un hôte)
# n'est PAS démarré ici : lancé en arrière-plan dans cet entrypoint, le démon
# sshd d'alpine échoue silencieusement au boot. Il est démarré de façon fiable
# via « exec » dans lab.clab.yml (uniquement sur le hosts-switch), comme pour le
# firewall.

# 7. Maintenir le conteneur actif sur les logs OVS
echo "=== $OVS_BRIDGE prêt (datapath: $OVS_DATAPATH) ==="
ovs-vsctl show
ovs-ofctl dump-flows "$OVS_BRIDGE" --no-stats

exec tail -f /var/log/openvswitch/ovs-vswitchd.log
