#!/bin/sh
# Démarre le serveur Caldera 5.x. Fusionne au passage les profils/capacités
# personnalisés montés en lecture seule dans /custom-data (voir
# configs/attaque/caldera) vers le répertoire data/ de Caldera, sans écraser
# le contenu livré avec Caldera.
set -e

# Caldera 5.x s'exécute depuis /usr/src/app ; les objets éditables (capacités,
# profils d'adversaire) sont chargés depuis data/ à cet emplacement.
CALDERA_DIR=/usr/src/app

if [ -d /custom-data ]; then
    echo "[attacker] Import des capacités et profils personnalisés..."
    cp -r /custom-data/. "$CALDERA_DIR/data/" 2>/dev/null || true
fi

cd "$CALDERA_DIR"

# --insecure : utilise conf/default.yml (identifiants et clés d'API par défaut,
# acceptable pour un labo isolé). Le serveur écoute sur 0.0.0.0:8888.
exec python3 server.py --insecure
