FROM wazuh/wazuh-manager:4.14.11
USER root
# openssh-clients : canal de la réponse active vers le firewall (blocage du C2).
RUN dnf install -y iproute iputils openssh-clients && dnf clean all

# Script de réponse active : blocage du C2 sur le firewall (déclenché sur
# détection d'exfiltration, règles 100010 / 100030). Exécuté par wazuh-execd.
COPY block-c2-firewall.sh /var/ossec/active-response/bin/block-c2-firewall.sh
RUN chown root:wazuh /var/ossec/active-response/bin/block-c2-firewall.sh \
    && chmod 750 /var/ossec/active-response/bin/block-c2-firewall.sh

# Script de réponse active : isolation réseau d'un hôte en lien avec le C2
# (déclenché sur balise C2 / corrélation, règles 100011 / 100030). Pose une
# règle OpenFlow « drop » sur le port du poste via le hosts-switch.
COPY isolate-host-ovs.sh /var/ossec/active-response/bin/isolate-host-ovs.sh
RUN chown root:wazuh /var/ossec/active-response/bin/isolate-host-ovs.sh \
    && chmod 750 /var/ossec/active-response/bin/isolate-host-ovs.sh

# NB : les règles SNMP (100201-100204) étaient auparavant ajoutées ici à
# local_rules.xml lors du build, mais elles étaient écrasées au démarrage par le
# bind-mount de local_rules.xml (copie /wazuh-config-mount -> /var/ossec).
# Elles sont désormais dans un fichier versionné et monté séparément :
#   configs/wazuh/config/wazuh_cluster/snmp_rules.xml -> etc/rules/snmp_rules.xml
# (voir le bloc « binds » du manager dans lab.clab.yml).
