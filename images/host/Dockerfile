FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    rsyslog iproute2 iputils-ping curl gnupg ca-certificates procps snmpd snmp \
    openssh-server openssh-client sshpass cron sudo \
    && curl -s https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --no-default-keyring --keyring gnupg-ring:/usr/share/keyrings/wazuh.gpg --import \
    && chmod 644 /usr/share/keyrings/wazuh.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" > /etc/apt/sources.list.d/wazuh.list \
    && apt-get update \
    && WAZUH_MANAGER="10.0.20.10" apt-get install -y --no-install-recommends wazuh-agent=4.14.11-1 \
    && sed -i "s/^deb /#deb /" /etc/apt/sources.list.d/wazuh.list \
    && rm -rf /var/lib/apt/lists/* \
    && sed -i '/imklog/s/^/#/' /etc/rsyslog.conf \
    && touch /var/log/syslog /var/log/auth.log

# Configuration SNMP
# load 4 : alerte si la charge CPU sur 1 min est supérieure à 4
# extend disk : retourne 0 si occupation <= 85%, 1 si espace libre < 15%
RUN printf '%s\n' \
    'agentAddress udp:161' \
    'rocommunity soc-ro 127.0.0.1' \
    'rocommunity soc-ro 10.0.20.0/24' \
    'load 4' \
    'extend disk /bin/sh -c '\''df -P / | awk "NR==2 && \\$5+0 > 85 {exit 1}"'\''' \
    > /etc/snmp/snmpd.conf

# Script de collecte SNMP dynamique (résout l'ifindex variable de eth1)
# 1.3.6.1.2.1.1.3.0                              : durée de fonctionnement du système (uptime)
# 1.3.6.1.4.1.2021.10.1.3.1                      : moyenne charge du CPU sur 1 min
# 1.3.6.1.4.1.2021.4.6.0                         : mémoire libre en Ko
# 1.3.6.1.4.1.2021.10.1.100.1                    : surcharge CPU sur moyenne 1 min, 0=OK, 1=ALERT
# 1.3.6.1.4.1.8072.1.3.2.3.1.4.4.100.105.115.107 : espace libre < 15% sur /, 0=OK, 1=ALERT
# 1.3.6.1.2.1.2.2.1.8.eth1_idx                   : statut de l'interface eth1, 1=up, 2=down
RUN printf '%s\n' \
    '#!/bin/sh' \
    'ETH1_IDX=$(cat /sys/class/net/eth1/ifindex 2>/dev/null)' \
    'OIDS="' \
    '  1.3.6.1.2.1.1.3.0' \
    '  1.3.6.1.4.1.2021.10.1.3.1' \
    '  1.3.6.1.4.1.2021.4.6.0' \
    '  1.3.6.1.4.1.2021.10.1.100.1' \
    '  1.3.6.1.4.1.8072.1.3.2.3.1.4.4.100.105.115.107' \
    '"' \
    '[ -n "$ETH1_IDX" ] && OIDS="$OIDS 1.3.6.1.2.1.2.2.1.8.${ETH1_IDX}"' \
    '/usr/bin/snmpget -v2c -c soc-ro -Oq 127.0.0.1 $OIDS | paste -sd " "' \
    > /usr/local/bin/snmp-poll.sh && chmod +x /usr/local/bin/snmp-poll.sh

# Règle Wazuh pour la remontée des données SNMP et syslog
RUN printf '%s\n' \
    '' \
    '<ossec_config>' \
    '  <wodle name="command">' \
    '    <disabled>no</disabled>' \
    '    <tag>snmp-local</tag>' \
    '    <command>/usr/local/bin/snmp-poll.sh</command>' \
    '    <interval>60s</interval>' \
    '    <ignore_output>no</ignore_output>' \
    '    <run_on_start>yes</run_on_start>' \
    '    <timeout>10</timeout>' \
    '  </wodle>' \
    '  <localfile>' \
    '    <log_format>syslog</log_format>' \
    '    <location>/var/log/syslog</location>' \
    '  </localfile>' \
    '  <localfile>' \
    '    <log_format>syslog</log_format>' \
    '    <location>/var/log/auth.log</location>' \
    '  </localfile>' \
    '</ossec_config>' \
    >> /var/ossec/etc/ossec.conf

# Surveillance d'intégrité de fichiers (FIM) ciblée pour le scénario APT :
# - /opt/donnees-sensibles : cible de l'exfiltration (tout changement est notable) ;
# - /tmp restreint (restrict) aux artefacts de l'attaque (binaire Sandcat,
#   archive « loot ») afin de limiter les faux positifs ;
# - répertoires de persistance (cron, systemd) : détection d'une tâche planifiée
#   ou d'un service déposé par l'attaquant (T1053.003 / T1543.002).
# Déclenche les règles Wazuh 554 (fichier ajouté) / 550 (fichier modifié).
RUN printf '%s\n' \
    '' \
    '<ossec_config>' \
    '  <syscheck>' \
    '    <disabled>no</disabled>' \
    '    <alert_new_files>yes</alert_new_files>' \
    '    <directories check_all="yes" realtime="yes" report_changes="yes">/opt/donnees-sensibles</directories>' \
    '    <directories check_all="yes" realtime="yes" restrict="sandcat|loot">/tmp</directories>' \
    '    <directories check_all="yes" realtime="yes" report_changes="yes">/etc/cron.d,/etc/cron.daily,/etc/cron.hourly,/etc/crontab</directories>' \
    '    <directories check_all="yes" realtime="yes">/var/spool/cron</directories>' \
    '    <directories check_all="yes" realtime="yes">/etc/systemd/system</directories>' \
    '    <directories check_all="yes" realtime="yes" report_changes="yes">/var/ossec/etc/ossec.conf</directories>' \
    '  </syscheck>' \
    '</ossec_config>' \
    >> /var/ossec/etc/ossec.conf

# Service SSH entre postes (prérequis du mouvement latéral et du bruit légitime).
# Compte de laboratoire volontairement faible (identifiants « volables »).
# AUCUNE valeur réelle : environnement de laboratoire isolé.
RUN useradd -m -s /bin/bash labuser \
    && echo 'labuser:labpass' | chpasswd \
    && ssh-keygen -A \
    && mkdir -p /run/sshd

# Mauvaise configuration sudo VOLONTAIRE : labuser peut exécuter n'importe quelle
# commande en root sans mot de passe. Modélise un vecteur d'élévation de
# privilèges classique (ATT&CK T1548.003 — Sudo and Sudo Caching) : l'agent
# pivoté (qui tourne en labuser) s'en sert pour installer la persistance et
# neutraliser la supervision en root. AUCUN usage réel : laboratoire isolé.
RUN echo 'labuser ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/labuser \
    && chmod 440 /etc/sudoers.d/labuser

# Générateur de fausses données sensibles (contenu factice aléatoire par poste).
COPY generate-fake-data.sh /usr/local/bin/generate-fake-data.sh
RUN chmod +x /usr/local/bin/generate-fake-data.sh

# Bruit « légitime » : activité utilisateur simulée exécutée par cron.
# Le fichier cron est posé À LA CONSTRUCTION (il entre dans la référence FIM =>
# aucune alerte), contrairement à une tâche de persistance déposée au runtime.
COPY noise.sh /usr/local/bin/noise.sh
RUN chmod 755 /usr/local/bin/noise.sh \
    && printf '%s\n' \
        '# Bruit legitime : activite utilisateur simulee (voir /usr/local/bin/noise.sh).' \
        '* * * * * labuser /usr/local/bin/noise.sh >/dev/null 2>&1' \
        > /etc/cron.d/lab-noise \
    && chmod 644 /etc/cron.d/lab-noise

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
