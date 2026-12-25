#!/usr/bin/env bash
# Simulation d'attaque du labo mini-SOC : host4 (10.0.10.40) -> host1 (10.0.10.10).
# La cible est codée en dur. Rien n'est écrit ni sur la source, ni sur la cible.
set -euo pipefail

# --- Configuration ---
readonly SOURCE_HOST="host4"
readonly SOURCE_IP="10.0.10.40"
readonly TARGET="10.0.10.10"
readonly IFACE="eth1"          # réseau du labo (eth0 = réseau de gestion, interdit)
readonly CONNECT_TIMEOUT=1     # secondes par port
readonly DELAY=0.2             # pause entre deux ports : 5 ports/s au maximum
readonly PORTS=(
    21 22 23 25 53 80 88 110 111 135
    139 143 389 443 445 465 587 993 995 1433
    1521 2049 3306 3389 5432 5900 6379 8080 8443 9200
)

usage() {
    echo "Usage: simulate.sh ping|scan (cible fixe : $TARGET)" >&2
}

refuse() {
    echo "REFUS : $1" >&2
    exit 2
}

# --- Garde-fous ---
check_args() {
    if [ "$#" -ne 1 ]; then
        usage
        refuse "un seul argument attendu, la cible n'est pas modifiable."
    fi
    case "$1" in
        ping|scan) ;;
        *) usage; refuse "argument non autorisé : '$1'." ;;
    esac
}

check_source() {
    local name route
    name="$(uname -n)"
    [ "$name" = "$SOURCE_HOST" ] \
        || refuse "exécution réservée à $SOURCE_HOST (machine actuelle : $name)."

    # Le trafic doit sortir par eth1 avec l'adresse du VLAN PC, jamais par 172.0.255.0/24
    route="$(ip -4 route get "$TARGET" 2>/dev/null || true)"
    [[ "$route " == *" dev $IFACE "* && "$route " == *" src $SOURCE_IP "* ]] \
        || refuse "la route vers $TARGET ne passe pas par $IFACE avec la source $SOURCE_IP."
}

# --- Simulations ---
run_ping() {
    ping -c 3 -W 2 -I "$IFACE" "$TARGET"
}

run_scan() {
    local port rc open=0 closed=0 filtered=0
    for port in "${PORTS[@]}"; do
        rc=0
        # Connexion TCP simple, refermée aussitôt, sans envoi de données
        timeout "$CONNECT_TIMEOUT" bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$TARGET" "$port" \
            2>/dev/null || rc=$?
        case "$rc" in
            0)   echo "  $port/tcp ouvert"; open=$((open + 1)) ;;
            124) echo "  $port/tcp sans réponse"; filtered=$((filtered + 1)) ;;
            *)   closed=$((closed + 1)) ;;
        esac
        sleep "$DELAY"
    done
    echo "Ports testés : ${#PORTS[@]} (ouverts : $open, fermés : $closed, sans réponse : $filtered)"
}

check_args "$@"
check_source

echo "[$(date -u +%FT%TZ)] Début : $1 $SOURCE_IP -> $TARGET"
"run_$1"
echo "[$(date -u +%FT%TZ)] Fin : $1"
