#!/bin/sh
# Simule un parc « hérité » : chaque nœud arrive avec ses propres écarts à la politique.
#   node1 : connexion root autorisée en SSH
#   web1  : un serveur FTP oublié (vsftpd) et /etc/shadow lisible par tous
# PASS_MAX_DAYS reste à sa valeur Ubuntu par défaut (99999) sur les deux nœuds.
set -e
docker exec layers-pcomp-node1 sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config
docker exec layers-pcomp-web1 apt-get install -y -qq vsftpd >/dev/null
docker exec layers-pcomp-web1 chmod 0644 /etc/shadow
echo "Écarts posés : node1 (root en SSH), web1 (vsftpd, /etc/shadow en 0644)."
