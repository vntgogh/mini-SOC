# Serveur distant « Internet » de l'attaquant (203.0.113.50).
# Héberge MITRE Caldera (C2 ATT&CK) : sert la charge utile (agent Sandcat =
# « malware » du phishing) et reçoit les données exfiltrées.
#
# Adaptation fidèle du Dockerfile OFFICIEL de Caldera (tag 5.3.0) :
#   https://github.com/mitre/caldera/blob/5.3.0/Dockerfile
# Rendu autonome (clone du dépôt au lieu de « ADD . ») pour que deploy.sh
# puisse construire depuis images/attacker/. Variante « slim » (plugins emu et
# atomic désactivés : inutiles ici et très volumineux).
#
# Construction longue et lourde (build de l'IHM via Node, dépendances Python/Go,
# accès Internet requis). Versions épinglées via les ARG ci-dessous.

# --- Étape 0 : récupération des sources Caldera (avec sous-modules) -----------
FROM debian:bookworm-slim AS src
ARG CALDERA_VERSION=5.3.0
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --recursive --depth 1 --branch "${CALDERA_VERSION}" \
        https://github.com/mitre/caldera.git /usr/src/app

# --- Étape 1 : construction de l'interface web (magma / VueJS) ----------------
FROM node:23 AS ui-build
WORKDIR /usr/src/app
COPY --from=src /usr/src/app /usr/src/app
RUN (cd plugins/magma && npm install && npm run build)

# --- Étape 2 : image d'exécution ----------------------------------------------
FROM debian:bookworm-slim AS runtime
ARG VARIANT=slim
ENV VARIANT=${VARIANT}
WORKDIR /usr/src/app

# Sources + IHM compilée (on ne récupère que le dist/ construit à l'étape 1).
COPY --from=src /usr/src/app /usr/src/app
COPY --from=ui-build /usr/src/app/plugins/magma/dist /usr/src/app/plugins/magma/dist

# Dépendances système (+ iproute2/ping pour le diagnostic réseau dans le labo).
RUN apt-get update && \
    apt-get --no-install-recommends -y install \
        git curl unzip python3-dev python3-pip golang-go mingw-w64 zlib1g gcc \
        ca-certificates iproute2 iputils-ping haproxy && \
    rm -rf /var/lib/apt/lists/*

# Correctif de fin de ligne (variante corrigée de l'officiel : passe par une copie
# pour ne pas vider le fichier en le lisant et l'écrivant en même temps).
RUN cd plugins/sandcat && cp ./update-agents.sh ./update-agents_orig.sh && \
    tr -d '\15\32' < ./update-agents_orig.sh > ./update-agents.sh

ARG TZ="UTC"
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# Dépendances Python de Caldera.
RUN pip3 install --break-system-packages --no-cache-dir -r requirements.txt

# Plugin atomic : désactivé en variante slim (retiré de la config par défaut).
RUN if [ ! -d "plugins/atomic/data/atomic-red-team" ] && [ "$VARIANT" = "full" ]; then \
        git clone --depth 1 https://github.com/redcanaryco/atomic-red-team.git \
            plugins/atomic/data/atomic-red-team; \
    else \
        sed -i '/\- atomic/d' conf/default.yml; \
    fi

# Plugin emu : non utilisé dans ce labo. On garde les étapes officielles mais on
# les rend tolérantes aux pannes (|| true) pour ne pas casser un build slim.
RUN if [ ! -d "plugins/emu/data/adversary-emulation-plans" ] && [ "$VARIANT" = "full" ]; then \
        git clone --depth 1 https://github.com/center-for-threat-informed-defense/adversary_emulation_library \
            plugins/emu/data/adversary-emulation-plans; \
    fi
RUN cd plugins/emu && ./download_payloads.sh || true

# Les clones ci-dessus génèrent de gros dossiers .git : on les supprime.
RUN (find . -type d -name ".git") | xargs rm -rf || true

# Dépendances Go + compilation/mise à jour des agents Sandcat.
RUN cd plugins/sandcat/gocat && go mod tidy && go mod download
RUN cd plugins/sandcat && ./update-agents.sh
RUN cd plugins/emu && pip3 install --break-system-packages -r requirements.txt || true

# --- Bonus : C2 plus réaliste (HTTPS + jitter) -------------------------------
# HTTPS : activation du plugin « ssl » de Caldera (haproxy en frontal, 8443 ->
#   8888, certificat auto-signé fourni par le plugin). L'agent Sandcat accepte
#   ce certificat (gocat : InsecureSkipVerify). Le canal C2 peut alors être
#   chiffré : les URI (/beacon, /file/upload) deviennent invisibles pour l'IDS,
#   d'où une détection par métadonnée TLS (règle Suricata 1000024).
# Jitter : intervalle de balise aléatoire (10 à 30 s) : beaconing non périodique
#   (plus dur à détecter par la régularité temporelle), tout en gardant une
#   cadence assez rapide pour que la chaîne APT, jouée pas à pas par le
#   planificateur « atomic » (1 capacité par balise), se déroule en un temps
#   raisonnable lors de la démonstration.
RUN sed -i '/^plugins:/a - ssl' conf/default.yml \
    && sed -i 's/^sleep_min:.*/sleep_min: 10/; s/^sleep_max:.*/sleep_max: 30/' conf/agents.yml

STOPSIGNAL SIGINT

# 8888 : IHM web + canal C2 HTTP (agents). Autres ports : canaux C2 optionnels.
EXPOSE 8888 8443 7010 7011/udp 7012 8853 8022 2222

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
