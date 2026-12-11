#!/bin/sh
# Lance un passage d'agent sur chaque nœud, dans un environnement donné.
# Usage : ci/run-agents.sh <environnement> [--noop]
set -u
ENV="$1"
shift
status=0
for node in layers-pcomp-node1 layers-pcomp-web1; do
  echo "--- $node"
  docker exec "$node" puppet agent --test --color=false --environment "$ENV" "$@"
  code=$?
  # Avec --test : 0 = rien à changer, 2 = des changements ; 1, 4 ou 6 = un échec
  case "$code" in
    0|2) ;;
    *) echo "Échec du passage sur $node (code $code)."; status=1 ;;
  esac
done
exit "$status"
