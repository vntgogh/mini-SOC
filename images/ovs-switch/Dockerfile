# Minimal Open vSwitch node for containerlab.
# Only busybox (from alpine) + the openvswitch package (ovsdb-server,
# ovs-vswitchd, ovs-vsctl, ovs-ofctl, ovs-appctl, ...).
FROM alpine:3.23

RUN apk add --no-cache openvswitch \
 && mkdir -p /etc/openvswitch /var/run/openvswitch /var/log/openvswitch

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Bridge settings (overridable from the containerlab topology via `env:`).
ENV OVS_BRIDGE=switch1 \
    OVS_PORTS="" \
    OVS_HWADDR="" \
    OVS_DPID="" \
    OVS_FAIL_MODE=secure \
    OVS_DATAPATH=netdev \
    OVS_PROTOCOLS="" \
    OVS_CONTROLLER="" \
    OVS_FLOWS_FILE="" \
    OVS_DEFAULT_FLOW="priority=0,actions=NORMAL"

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
