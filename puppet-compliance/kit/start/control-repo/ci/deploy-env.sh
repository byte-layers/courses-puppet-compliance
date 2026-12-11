#!/bin/sh
# Copie ce dépôt sur le serveur Puppet comme environnement, puis installe ses modules du Forge.
# Usage, depuis la racine du dépôt : ci/deploy-env.sh <environnement>
set -eu
ENV="$1"
SERVER=layers-pcomp-server
DIR="/etc/puppetlabs/code/environments/$ENV"

# Qui a déployé : l'adresse du pipeline, ou le poste. Lu par les vérifications du lab,
# et utile pour retrouver l'origine d'un environnement.
echo "${CI_PIPELINE_URL:-poste $(hostname)}" > .deployed-by

docker exec -u root "$SERVER" rm -rf "$DIR"
docker exec -u root "$SERVER" mkdir -p /etc/puppetlabs/code/environments
docker cp . "$SERVER:$DIR"
docker exec -u root -w "$DIR" "$SERVER" r10k puppetfile install
docker exec -u root "$SERVER" chown -R puppet:puppet "$DIR"
echo "Environnement $ENV déployé sur le serveur."
