FROM wazuh/wazuh-manager:4.14.11
USER root
RUN dnf install -y iproute iputils && dnf clean all

# Règles Wazuh pour la remontée des données SNMP
# 100201 : règle de base pour la remontée des données SNMP
# 100202 : alerte si la charge CPU sur 1 min est supérieure au seuil
# 100203 : alerte si l'espace disque libre est inférieur au seuil
# 100204 : alerte si l'interface réseau eth1 était à l'état DOWN
RUN printf '%s\n' \
    '' \
    '<group name="snmp,">' \
    '  <rule id="100201" level="3">' \
    '    <location>snmp-local</location>' \
    '    <description>Télémétrie SNMP reçue de l'\''agent</description>' \
    '  </rule>' \
    '  <rule id="100202" level="10">' \
    '    <if_sid>100201</if_sid>' \
    '    <match>iso.3.6.1.4.1.2021.10.1.100.1 1</match>' \
    '    <description>Alerte SNMP : surcharge CPU (moyenne 1 min supérieure au seuil)</description>' \
    '  </rule>' \
    '  <rule id="100203" level="10">' \
    '    <if_sid>100201</if_sid>' \
    '    <match>iso.3.6.1.4.1.8072.1.3.2.3.1.4.4.100.105.115.107 1</match>' \
    '    <description>Alerte SNMP : espace disque libre inférieur à 15 %</description>' \
    '  </rule>' \
    '  <rule id="100204" level="10">' \
    '    <if_sid>100201</if_sid>' \
    '    <regex>iso\.3\.6\.1\.2\.1\.2\.2\.1\.8\.[0-9]+ 2</regex>' \
    '    <description>Alerte SNMP : interface réseau eth1 à l'\''état DOWN</description>' \
    '  </rule>' \
    '</group>' \
    >> /var/ossec/etc/rules/local_rules.xml
