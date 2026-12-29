#!/bin/sh
set -e

rsyslogd
/usr/sbin/snmpd -Lsd -Lf /var/log/snmpd.log -p /run/snmpd.pid
# Serveur SSH (mouvement latéral + bruit légitime inter-hôtes)
mkdir -p /run/sshd
/usr/sbin/sshd
# Dépôt des fausses données sensibles AVANT l'agent Wazuh (intégration à la
# référence FIM : pas de bruit de détection au démarrage).
/usr/local/bin/generate-fake-data.sh
/var/ossec/bin/wazuh-control start

exec sleep infinity
