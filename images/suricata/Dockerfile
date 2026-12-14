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
ENTRYPOINT ["sleep", "infinity"]