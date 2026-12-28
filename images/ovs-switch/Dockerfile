# Minimal Open vSwitch node for containerlab.
FROM alpine:3.23

RUN apk add --no-cache openvswitch \
 && mkdir -p /etc/openvswitch /var/run/openvswitch /var/log/openvswitch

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
