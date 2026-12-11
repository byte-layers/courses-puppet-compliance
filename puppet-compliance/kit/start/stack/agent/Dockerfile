# Image « nœud » du lab : Ubuntu 24.04, systemd, OpenSSH et l'agent OpenVox (Puppet 8 open source).
# C'est l'image du cours « Puppet — premiers pas », plus le serveur SSH dont la politique règle
# la configuration. systemd tourne en PID 1 : le conteneur se lance en mode privilégié, avec un
# cgroupns privé et /run en tmpfs (voir ../compose.yml).
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus ca-certificates curl wget gnupg less vim-tiny iproute2 procps \
      openssh-server \
 && wget -q -O /tmp/openvox8-release.deb https://apt.voxpupuli.org/openvox8-release-ubuntu24.04.deb \
 && dpkg -i /tmp/openvox8-release.deb \
 && apt-get update \
 && apt-get install -y --no-install-recommends openvox-agent \
 && rm -f /tmp/openvox8-release.deb

# Les listes apt restent dans l'image : la ressource `package` lance apt-get sans apt-get update.

ENV PATH=/opt/puppetlabs/bin:/opt/puppetlabs/puppet/bin:$PATH

STOPSIGNAL SIGRTMIN+3
CMD ["/lib/systemd/systemd"]
