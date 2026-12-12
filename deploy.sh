#!/usr/bin/env bash
set -euo pipefail

# --- Configuration (à adapter si le nom de ton fichier .clab.yml diffère) ---
IMAGE_NAME="secres/ovs-switch:1.0"
BUILD_DIR="images/ovs-switch"
TOPO_FILE="${1:-lab.clab.yml}"

# 1. Vérifier que les fichiers requis existent
if [ ! -f "$BUILD_DIR/Dockerfile" ]; then
    echo "Erreur : $BUILD_DIR/Dockerfile introuvable."
    exit 1
fi

if [ ! -f "$TOPO_FILE" ]; then
    echo "Erreur : fichier de topologie '$TOPO_FILE' introuvable."
    exit 1
fi

# 2. Calculer l'empreinte actuelle du dossier de build (Dockerfile + entrypoint.sh)
CURRENT_HASH=$(find "$BUILD_DIR" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | awk '{print $1}')

# 3. Récupérer l'empreinte enregistrée dans l'image locale (vide si l'image n'existe pas)
IMAGE_HASH=$(docker inspect -f '{{index .Config.Labels "build.hash"}}' "$IMAGE_NAME" 2>/dev/null || true)

# 4. Construire l'image uniquement si nécessaire
if [ -z "$IMAGE_HASH" ]; then
    echo "[1/2] Image '$IMAGE_NAME' absente localement -> Construction..."
    docker build --label "build.hash=$CURRENT_HASH" -t "$IMAGE_NAME" "$BUILD_DIR"
elif [ "$CURRENT_HASH" != "$IMAGE_HASH" ]; then
    echo "[1/2] Modification détectée dans '$BUILD_DIR' -> Reconstruction de '$IMAGE_NAME'..."
    docker build --label "build.hash=$CURRENT_HASH" -t "$IMAGE_NAME" "$BUILD_DIR"
else
    echo "[1/2] Image '$IMAGE_NAME' déjà à jour -> Build ignoré."
fi

# 5. Déployer la topologie Containerlab
echo "[2/2] Lancement de Containerlab ($TOPO_FILE)..."
sudo containerlab deploy -t "$TOPO_FILE" --reconfigure
