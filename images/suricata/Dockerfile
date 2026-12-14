FROM jasonish/suricata:8.0
USER root
RUN dnf install -y iproute iputils && dnf clean all
ENTRYPOINT ["sleep", "infinity"]