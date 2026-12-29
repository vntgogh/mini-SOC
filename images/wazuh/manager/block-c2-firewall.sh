#!/bin/bash
# Réponse active Wazuh — blocage du serveur C2 sur le firewall.
#
# Déclenché par le manager (location: server) sur les règles d'exfiltration
# (100010 / T1041) et de corrélation de campagne (100030). Le manager se
# connecte en SSH au firewall (clé dédiée, injectée au déploiement) et ajoute
# l'adresse du C2 à l'ensemble nftables « blocked_c2 », ce qui coupe le canal
# d'exfiltration (y compris une connexion déjà établie).
#
# Protocole Wazuh 4.x : le message d'active-response arrive en JSON sur stdin,
# avec un champ « command » valant « add » (déclenchement) ou « delete »
# (expiration). Ici le blocage est permanent (timeout_allowed=no) : on n'agit
# que sur « add ».
#
# Laboratoire isolé, données/serveurs factices : aucune cible réelle.
set -u

# --- Paramètres ---
readonly C2_IP="203.0.113.50"          # serveur C2 « Internet » du scénario
readonly FW_IP="10.0.20.1"             # firewall, interface SOC (eth2)
readonly SSH_KEY="/var/ossec/active-response/bin/.ar_fw_key"
readonly LOG="/var/ossec/logs/active-responses.log"

log() { echo "$(date '+%Y/%m/%d %H:%M:%S') block-c2-firewall: $*" >> "$LOG"; }

# --- Lecture du message d'active-response (JSON sur stdin) ---
read -r INPUT

# N'agir que sur la commande « add ».
if ! printf '%s' "$INPUT" | grep -q '"command":[[:space:]]*"add"'; then
    log "commande non-add ignoree"
    exit 0
fi

# --- Blocage du C2 sur le firewall via SSH ---
# « add element » est idempotent du point de vue du scénario : si l'adresse est
# déjà présente, nft renvoie une erreur bénigne que l'on neutralise.
if ssh -i "$SSH_KEY" \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o BatchMode=yes \
       -o ConnectTimeout=5 \
       "root@${FW_IP}" \
       "nft add element inet firewall blocked_c2 { ${C2_IP} } 2>/dev/null; nft list set inet firewall blocked_c2" \
       >> "$LOG" 2>&1; then
    log "C2 ${C2_IP} bloque sur le firewall ${FW_IP}"
else
    log "ECHEC du blocage de ${C2_IP} sur ${FW_IP} (firewall/cle SSH injoignable ?)"
    exit 1
fi

exit 0
