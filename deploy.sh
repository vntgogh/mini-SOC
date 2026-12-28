#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
IMAGES=(
    "secres/ovs-switch:1.0|images/ovs-switch"
    "secres/wazuh-manager:4.14.11|images/wazuh/manager"
    "secres/wazuh-indexer:4.14.11|images/wazuh/indexer"
    "secres/wazuh-dashboard:4.14.11|images/wazuh/dashboard"
    "secres/host:1.0|images/host"
    "secres/suricata:1.0|images/suricata"
    "secres/firewall:1.0|images/firewall"
    "secres/attacker:1.0|images/attacker"
)
TOPO_FILE="${1:-lab.clab.yml}"

if [ ! -f "$TOPO_FILE" ]; then
    echo "Erreur : fichier de topologie '$TOPO_FILE' introuvable."
    exit 1
fi

# 1. Construire ou mettre à jour les images locales si leur dossier a changé
echo "[1/4] Vérification des images Docker..."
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
echo "[2/4] Vérification des certificats SSL Wazuh..."
if [ ! -f configs/wazuh/config/wazuh_indexer_ssl_certs/root-ca.pem ]; then
    (cd configs/wazuh && docker compose -f generate-indexer-certs.yml run --rm generator)
else
    echo "  - Certificats déjà présents -> Génération ignorée."
fi

# 3. Déployer la topologie Containerlab
echo "[3/4] Lancement de Containerlab ($TOPO_FILE)..."
sudo containerlab deploy -t "$TOPO_FILE" --reconfigure

# 4. Afficher les accès aux interfaces
echo "[4/4] Interfaces d'accès..."
echo
echo "  --- Tableau de bord Wazuh (SOC) ---"
# Recherche du conteneur du tableau de bord (indépendant du préfixe/nom du labo).
DASH_CTR="$(docker ps --filter 'name=wazuh-dashboard' --format '{{.Names}}' 2>/dev/null | head -n1 || true)"
if [ -z "$DASH_CTR" ]; then
    echo "  Conteneur 'wazuh-dashboard' introuvable (déploiement incomplet ?)."
else
    # Lookup : port publié sur l'hôte qui pointe vers le port 5601 du conteneur.
    DASH_HOSTPORT="$(docker port "$DASH_CTR" 5601/tcp 2>/dev/null | head -n1 || true)"
    [ -n "$DASH_HOSTPORT" ] || DASH_HOSTPORT="127.0.0.1:8443"
    DASH_URL="https://${DASH_HOSTPORT}"

    # Attente bornée de la disponibilité : le tableau de bord met ~1 à 2 min à démarrer.
    DASH_READY=0
    if command -v curl >/dev/null 2>&1; then
        printf "  Attente du démarrage du tableau de bord"
        for _ in $(seq 1 24); do
            if curl -k -s -o /dev/null --max-time 2 "$DASH_URL"; then
                DASH_READY=1
                break
            fi
            printf "."
            sleep 5
        done
        printf "\n"
    fi

    if [ "$DASH_READY" -eq 1 ]; then
        echo "  ✓ Tableau de bord Wazuh prêt :"
    else
        echo "  ⚠ Le tableau de bord ne répond pas encore (il peut mettre 1 à 2 min de plus) :"
    fi
    echo "      URL          : $DASH_URL"
    echo "      Utilisateur  : admin"
    echo "      Mot de passe : SecretPassword"
fi

echo
echo "  --- Interface MITRE Caldera (C2 attaquant) ---"
echo "      URL          : http://172.0.255.53:8888"
echo "      Utilisateur  : admin"
echo "      Mot de passe : admin"
