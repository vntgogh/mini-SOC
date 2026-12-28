#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
IMAGES=(
    "secres/ovs-switch:1.0"
    "secres/host:1.0"
    "quay.io/frrouting/frr:containerlab-10.7.1"
    "wazuh/wazuh-certs-generator:0.0.5"
    "secres/wazuh-manager:4.14.11"
    "secres/wazuh-indexer:4.14.11"
    "secres/wazuh-dashboard:4.14.11"
    "secres/suricata:1.0"
    "secres/attacker:1.0"
)
TOPO_FILE="lab.clab.yml"
REMOVE_IMAGES=false

# --- Analyse des arguments ---
while [[ $# -gt 0 ]]; do
    case "$1" in
        -i|--rmi)
            REMOVE_IMAGES=true
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [fichier.clab.yml] [-i|--rmi]"
            exit 0
            ;;
        -*)
            echo "Option inconnue : $1" >&2
            echo "Usage: $0 [fichier.clab.yml] [-i|--rmi]" >&2
            exit 1
            ;;
        *)
            TOPO_FILE="$1"
            shift
            ;;
    esac
done

# 1. Détruire le lab Containerlab et nettoyer les fichiers/réseaux générés
if [ -f "$TOPO_FILE" ]; then
    echo "[1/2] Arrêt et nettoyage du lab Containerlab ($TOPO_FILE)..."
    sudo containerlab destroy -t "$TOPO_FILE" --cleanup
else
    echo "[1/2] Fichier '$TOPO_FILE' introuvable -> Arrêt du lab ignoré."
fi

# 2. Supprimer les images de la liste uniquement si --rmi est activé
if [ "$REMOVE_IMAGES" = true ]; then
    echo "[2/2] Suppression des images Docker..."
    for img in "${IMAGES[@]}"; do
        if docker image inspect "$img" >/dev/null 2>&1; then
            echo "  - Suppression de '$img'..."
            docker rmi "$img"
        else
            echo "  - Image '$img' déjà absente -> Ignorée."
        fi
    done
else
    echo "[2/2] Images locales conservées (utilisez --rmi pour les supprimer)."
fi

echo "Nettoyage terminé."
