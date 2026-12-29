#!/bin/bash
# Réponse active Wazuh — isolation réseau d'un hôte en communication avec le C2.
#
# Déclenchée par le manager (location: server) sur l'exfiltration (100010 /
# T1041) et la corrélation de campagne (100030) — pas la simple balise C2, afin
# de laisser la balise puis l'exfiltration être observées avant la réponse. Le
# manager identifie l'hôte fautif (adresse source interne 10.0.10.x de l'alerte),
# le mappe sur le
# port du commutateur d'entreprise, puis se connecte en SSH au hosts-switch pour
# y poser une règle OpenFlow qui bloque ce port (ovs-ofctl add-flow ... drop).
# L'hôte est alors coupé du réseau : le canal C2/exfiltration est neutralisé.
#
# Mappage des postes (dernier octet / 10 -> numéro de port OpenFlow) :
#   host1 10.0.10.10 -> p1    host3 10.0.10.30 -> p3
#   host2 10.0.10.20 -> p2    host4 10.0.10.40 -> p4
#
# Protocole Wazuh 4.x : message JSON sur stdin, champ « command » (add/delete).
# Isolation permanente (timeout_allowed=no) : on n'agit que sur « add ».
#
# Laboratoire isolé, serveurs/données factices : aucune cible réelle.
set -u

# --- Paramètres ---
readonly SW_IP="172.0.255.100"     # hosts-switch, interface d'administration
readonly SW_BRIDGE="switch"        # nom du bridge OVS (OVS_BRIDGE)
readonly SSH_KEY="/var/ossec/active-response/bin/.ar_fw_key"
readonly LOG="/var/ossec/logs/active-responses.log"

log() { echo "$(date '+%Y/%m/%d %H:%M:%S') isolate-host-ovs: $*" >> "$LOG"; }

# --- Lecture du message d'active-response (JSON sur stdin) ---
read -r INPUT

if ! printf '%s' "$INPUT" | grep -q '"command":[[:space:]]*"add"'; then
    log "commande non-add ignoree"
    exit 0
fi

# --- Identification de l'hôte fautif (adresse source interne de l'alerte) ---
HOST_IP=$(printf '%s' "$INPUT" \
    | grep -oE '"src_ip":"10\.0\.10\.[0-9]{1,3}"' | head -1 \
    | grep -oE '10\.0\.10\.[0-9]{1,3}')

if [ -z "$HOST_IP" ]; then
    log "aucune adresse source interne 10.0.10.x dans l'alerte, abandon"
    exit 0
fi

# Mappage IP -> port (dernier octet / 10). Postes valides : .10 .20 .30 .40.
LAST="${HOST_IP##*.}"
PORT=$(( LAST / 10 ))
if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 4 ] || [ $(( PORT * 10 )) -ne "$LAST" ]; then
    log "adresse $HOST_IP hors de la plage des postes (p1-p4), abandon"
    exit 0
fi

# --- Isolation : blocage du port de l'hôte sur le hosts-switch ---
# add-flow est idempotent (un même match remplace la règle existante).
if ssh -i "$SSH_KEY" \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o BatchMode=yes \
       -o ConnectTimeout=5 \
       "root@${SW_IP}" \
       "ovs-ofctl add-flow ${SW_BRIDGE} priority=65000,in_port=${PORT},actions=drop; ovs-ofctl dump-flows ${SW_BRIDGE} | grep in_port=${PORT}" \
       >> "$LOG" 2>&1; then
    log "hote ${HOST_IP} isole (port p${PORT} du hosts-switch bloque)"
else
    log "ECHEC de l'isolation de ${HOST_IP} (p${PORT}) sur ${SW_IP} (switch/cle SSH injoignable ?)"
    exit 1
fi

exit 0
