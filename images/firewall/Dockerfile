FROM alpine:3.23

# openssh : canal de la réponse active Wazuh. Le manager s'y connecte en SSH
# (authentification par clé publique uniquement) pour poser à chaud la règle de
# blocage du C2 détecté (nft add element ... blocked_c2).
RUN apk add --no-cache iproute2 nftables openssh \
    && ssh-keygen -A \
    && sed -i 's/^#*PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config \
    && sed -i 's/^#*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config \
    && sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config \
    && mkdir -p /root/.ssh && chmod 700 /root/.ssh
