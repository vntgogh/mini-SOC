#!/bin/bash
# Génération de fausses données « sensibles » au démarrage du conteneur.
#
# Objectif : chaque poste de l'entreprise possède des données plausibles et
# DIFFÉRENTES, présentes AVANT toute attaque (cible réaliste d'exfiltration).
# Exécuté par l'entrypoint AVANT le démarrage de l'agent Wazuh, afin que ces
# fichiers entrent dans la référence FIM initiale (aucun bruit de détection au
# démarrage : seules les actions de l'attaque seront relevées).
#
# AUCUNE donnée réelle : contenu entièrement factice, laboratoire isolé.
set -eu

DATA_DIR="/opt/donnees-sensibles"
mkdir -p "$DATA_DIR"

# Idempotence : si les données ont déjà été générées (redémarrage du conteneur),
# ne pas les regénérer afin de préserver la référence FIM établie.
if [ -f "$DATA_DIR/.genere" ]; then
    exit 0
fi

# Entier aléatoire dans [min,max] (shuf = coreutils, source /dev/urandom).
rand() { shuf -i "$1-$2" -n1; }

NOMS="Dupont Martin Bernard Durand Petit Robert Richard Moreau Simon Laurent Garcia Roux Fontaine Chevalier Lefevre"
PRENOMS="Alex Camille Dominique Claude Sacha Charlie Maxime Yael Noa Lou Eli Sam Remy Jules Ines"

# clients.csv : nombre de lignes aléatoire (3 à 8).
N=$(rand 3 8)
{
    echo "id,nom,prenom,email,iban"
    for i in $(seq 1 "$N"); do
        nom=$(echo "$NOMS" | tr ' ' '\n' | shuf -n1)
        prenom=$(echo "$PRENOMS" | tr ' ' '\n' | shuf -n1)
        iban=$(printf 'FR%02d %04d %04d %04d' "$(rand 10 99)" "$(rand 1000 9999)" "$(rand 1000 9999)" "$(rand 1000 9999)")
        echo "${i},${nom},${prenom},${prenom,,}.${nom,,}@example.invalid,${iban}"
    done
} > "$DATA_DIR/clients.csv"

# identifiants.txt : faux secrets (nombre d'entrées aléatoire).
{
    echo "# FICHIER FACTICE DE LABORATOIRE - aucune valeur réelle"
    echo "admin:$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c "$(rand 10 16)")"
    echo "vpn:$(tr -dc 'a-f0-9' </dev/urandom | head -c 32)"
    [ "$(rand 0 1)" = "1" ] && echo "db:$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c "$(rand 12 18)")"
} > "$DATA_DIR/identifiants.txt"

echo "ATTENTION : contenu factice destiné au laboratoire mini-SOC ($(uname -n))." \
    > "$DATA_DIR/LISEZMOI.txt"

# Certains postes (~50 %) hébergent en plus une fausse clé privée.
if [ "$(rand 0 1)" = "1" ]; then
    {
        echo "-----BEGIN PRIVATE KEY-----"
        tr -dc 'A-Za-z0-9+/' </dev/urandom | head -c "$(rand 200 400)"
        echo ""
        echo "-----END PRIVATE KEY-----"
    } > "$DATA_DIR/backup.key"
fi

touch "$DATA_DIR/.genere"
