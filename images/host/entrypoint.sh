#!/bin/sh
set -e

rsyslogd
/usr/sbin/snmpd -Lsd -Lf /var/log/snmpd.log -p /run/snmpd.pid
/var/ossec/bin/wazuh-control start

exec sleep infinity
