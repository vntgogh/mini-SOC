FROM jasonish/suricata:8.0.8
USER root

# Installation de l'agent Wazuh
RUN rpm --import https://packages.wazuh.com/key/GPG-KEY-WAZUH \
    && printf '%s\n' \
        '[wazuh]' \
        'gpgcheck=1' \
        'gpgkey=https://packages.wazuh.com/key/GPG-KEY-WAZUH' \
        'enabled=1' \
        'name=EL-$releasever - Wazuh' \
        'baseurl=https://packages.wazuh.com/4.x/yum/' \
        'protect=1' \
        > /etc/yum.repos.d/wazuh.repo \
    && WAZUH_MANAGER="10.0.20.10" dnf install -y iproute iputils wazuh-agent-4.14.11-1 \
    && sed -i "s/^enabled=1/enabled=0/" /etc/yum.repos.d/wazuh.repo \
    && dnf clean all 

# Lecture des alertes JSON de Suricata par l'agent Wazuh
RUN printf '%s\n' \
    '' \
    '<ossec_config>' \
    '  <localfile>' \
    '    <log_format>json</log_format>' \
    '    <location>/var/log/suricata/eve.json</location>' \
    '  </localfile>' \
    '</ossec_config>' \
    >> /var/ossec/etc/ossec.conf

# Jeu de règles Emerging Threats Open, récupéré au build (nécessite Internet).
# Stratégie « tout désactivé par défaut, activation ciblée » pour limiter les
# faux positifs : disable.conf désactive TOUTES les règles (re:.*), puis
# enable.conf en réactive un minimum utile à nos scénarios :
#   - téléchargement d'un binaire ELF (charge utile Sandcat) ;
#   - reconnaissance / scan de ports (scénario de scan SYN).
# Les règles spécifiques à Caldera (balise /beacon, exfil /file/upload...) sont
# fournies à part dans configs/suricata/local.rules (ET ne les connaît pas).
RUN printf '%s\n' 're:.*' > /etc/suricata/disable.conf \
 && printf '%s\n' \
      '# Charge utile : téléchargement d un binaire ELF' \
      're:ELF file download' \
      '# Reconnaissance : scan de ports' \
      're:SYN Scan' \
      're:Nmap' \
    > /etc/suricata/enable.conf \
 && suricata-update --no-test \
      --disable-conf /etc/suricata/disable.conf \
      --enable-conf /etc/suricata/enable.conf \
    || echo "AVERTISSEMENT : suricata-update a echoue (pas d Internet au build ?) ; seules les regles custom seront chargees."

ENTRYPOINT ["sleep", "infinity"]