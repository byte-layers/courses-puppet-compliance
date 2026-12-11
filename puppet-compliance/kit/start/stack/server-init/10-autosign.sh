#!/bin/bash
# Hook lancé par l'image openvoxserver avant sa configuration (pre-default).
# Il écrit la liste des certificats signés automatiquement : OpenVoxDB et les deux nœuds du lab.
# (Un autosign.conf monté depuis l'hôte serait vu comme exécutable : d'où ce script.)
cat > /etc/puppetlabs/puppet/autosign.conf <<'LIST'
openvoxdb
node1
web1
LIST
chmod 0644 /etc/puppetlabs/puppet/autosign.conf
