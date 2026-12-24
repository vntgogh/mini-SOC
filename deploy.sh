#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
IMAGES=(
    "secres/ovs-switch:1.0|images/ovs-switch"
    "secres/wazuh-manager:4.14.11|images/wazuh/manager"
    "secres/wazuh-indexer:4.14.11|images/wazuh/indexer"
    "secres/wazuh-dashboard:4.14.11|images/wazuh/dashboard"
    "secres/host:1.0|images/host"
<<<<<<< HEAD
    "secres/suricata:1.0|images/suricata"
=======
    "secres/firewall:1.0|images/firewall"
>>>>>>> e4a258e160869ca8f130a1c46416250e416a1a2b
)
TOPO_FILE="${1:-lab.clab.yml}"

if [ ! -f "$TOPO_FILE" ]; then
    echo "Erreur : fichier de topologie '$TOPO_FILE' introuvable."
    exit 1
fi

# 1. Construire ou mettre à jour les images locales si leur dossier a changé
echo "[1/3] Vérification des images Docker..."
for entry in "${IMAGES[@]}"; do
    IMAGE_NAME="${entry%%|*}"
    BUILD_DIR="${entry##*|}"

    if [ ! -f "$BUILD_DIR/Dockerfile" ]; then
        echo "Erreur : $BUILD_DIR/Dockerfile introuvable."
        exit 1
    fi

    CURRENT_HASH=$(find "$BUILD_DIR" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | awk '{print $1}')
    IMAGE_HASH=$(docker inspect -f '{{index .Config.Labels "build.hash"}}' "$IMAGE_NAME" 2>/dev/null || true)

    if [ -z "$IMAGE_HASH" ] || [ "$IMAGE_HASH" = "<no value>" ]; then
        echo "  - Image '$IMAGE_NAME' absente ou sans empreinte -> Construction..."
        docker build --label "build.hash=$CURRENT_HASH" -t "$IMAGE_NAME" "$BUILD_DIR"
    elif [ "$CURRENT_HASH" != "$IMAGE_HASH" ]; then
        echo "  - Modification détectée dans '$BUILD_DIR' -> Reconstruction de '$IMAGE_NAME'..."
        docker build --label "build.hash=$CURRENT_HASH" -t "$IMAGE_NAME" "$BUILD_DIR"
    else
        echo "  - Image '$IMAGE_NAME' déjà à jour -> Build ignoré."
    fi
done

# 2. Générer les certificats SSL pour Wazuh si nécessaire
echo "[2/3] Vérification des certificats SSL Wazuh..."
if [ ! -f configs/wazuh/config/wazuh_indexer_ssl_certs/root-ca.pem ]; then
    (cd configs/wazuh && docker compose -f generate-indexer-certs.yml run --rm generator)
else
    echo "  - Certificats déjà présents -> Génération ignorée."
fi

# 3. Déployer la topologie Containerlab
echo "[3/3] Lancement de Containerlab ($TOPO_FILE)..."
sudo containerlab deploy -t "$TOPO_FILE" --reconfigure
