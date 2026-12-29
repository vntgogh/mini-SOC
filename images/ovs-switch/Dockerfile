# Minimal Open vSwitch node for containerlab.
FROM alpine:3.23

# openssh : canal de la réponse active Wazuh (isolation d'un hôte compromis).
# Le manager s'y connecte en SSH (clé publique uniquement) pour poser à chaud
# une règle OpenFlow de blocage du port du poste détecté (ovs-ofctl add-flow).
RUN apk add --no-cache openvswitch openssh \
 && mkdir -p /etc/openvswitch /var/run/openvswitch /var/log/openvswitch \
 && ssh-keygen -A \
 && sed -i 's/^#*PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config \
 && sed -i 's/^#*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config \
 && sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config \
 && mkdir -p /root/.ssh && chmod 700 /root/.ssh

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Bridge settings (overridable from the containerlab topology via `env:`).
ENV OVS_BRIDGE=switch \
    OVS_PORTS="" \
    OVS_HWADDR="" \
    OVS_DPID="" \
    OVS_FAIL_MODE=secure \
    OVS_DATAPATH=netdev \
    OVS_PROTOCOLS="" \
    OVS_CONTROLLER="" \
    OVS_FLOWS_FILE="" \
    OVS_DEFAULT_FLOW="priority=0,actions=NORMAL" \
    OVS_MIRROR_SRC_PORTS="" \
    OVS_MIRROR_DST_PORT=""

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
