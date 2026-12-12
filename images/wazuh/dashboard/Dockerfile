FROM wazuh/wazuh-dashboard:4.14.11
USER root
RUN dnf install -y iproute iputils && dnf clean all
USER wazuh-dashboard
