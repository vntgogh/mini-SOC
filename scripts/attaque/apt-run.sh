#!/usr/bin/env bash
# Lance l'opération d'exfiltration APT via l'API REST de Caldera, puis affiche
# l'état et les données reçues côté serveur C2.
#
# À exécuter depuis la racine du dépôt sur l'hôte Containerlab (accès au
# serveur C2 via son adresse de gestion, ou via le réseau du labo).
#
#   ./scripts/attaque/apt-run.sh
#
# Prérequis : l'agent Sandcat doit déjà tourner sur host4
# (voir scripts/attaque/apt-victim-setup.sh), et le serveur Caldera doit être
# démarré. Nécessite curl et jq.
set -euo pipefail

# --- Configuration ---
# Adresse de gestion du conteneur attaquant (atteignable depuis l'hôte clab).
readonly C2_URL="${C2_URL:-http://172.0.255.53:8888}"
readonly API_KEY="${API_KEY:-ADMIN123}"          # clé d'API « red » par défaut (conf/default.yml)
readonly ADVERSARY_ID="33618d7f-ca6e-490c-87cb-4c767bd11304"
readonly GROUP="red"
readonly C2_CONTAINER="secres-soc-attacker"
readonly OP_NAME="apt-exfil-$(date +%H%M%S)"

command -v jq >/dev/null || { echo "jq requis" >&2; exit 1; }

api() { curl -s -H "KEY: $API_KEY" -H "Content-Type: application/json" "$@"; }

echo "[1/5] Vérification du serveur C2 ($C2_URL)"
api "$C2_URL/api/v2/health" >/dev/null || { echo "serveur C2 injoignable" >&2; exit 1; }

echo "[2/5] Sélection du planificateur 'atomic' et de la source 'basic'"
planner_id="$(api "$C2_URL/api/v2/planners" | jq -r '.[] | select(.name=="atomic") | .id' | head -n1)"
source_id="$(api "$C2_URL/api/v2/sources"  | jq -r '.[] | select(.name=="basic")  | .id' | head -n1)"
[ -n "$planner_id" ] || { echo "planificateur 'atomic' introuvable" >&2; exit 1; }
echo "    planner=$planner_id source=${source_id:-<aucune>}"

echo "[3/5] Création et lancement de l'opération '$OP_NAME'"
payload="$(jq -n \
    --arg name "$OP_NAME" --arg adv "$ADVERSARY_ID" --arg grp "$GROUP" \
    --arg plan "$planner_id" --arg src "$source_id" \
    '{name:$name, adversary:{adversary_id:$adv}, group:$grp,
      planner:{id:$plan}, source:{id:$src}, state:"running", auto_close:true}')"
op_id="$(api -X POST "$C2_URL/api/v2/operations" -d "$payload" | jq -r '.id')"
[ -n "$op_id" ] && [ "$op_id" != "null" ] || { echo "échec de création de l'opération" >&2; exit 1; }
echo "    operation id=$op_id"

echo "[4/5] Attente de la fin de l'opération"
for _ in $(seq 1 60); do
    state="$(api "$C2_URL/api/v2/operations/$op_id" | jq -r '.state')"
    echo "    état : $state"
    case "$state" in finished|cleanup|out_of_time) break ;; esac
    sleep 5
done

echo "[5/5] Données reçues côté serveur C2 (répertoire d'exfiltration)"
docker exec "$C2_CONTAINER" sh -c \
    'find /tmp/caldera /usr/src/app/data/exfil -type f 2>/dev/null | xargs -r ls -l' \
    || echo "    (aucune donnée trouvée ou conteneur $C2_CONTAINER absent)"

echo "Terminé. Détail complet dans l'interface Caldera : $C2_URL"
