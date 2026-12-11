#!/bin/sh
# Mesure la conformité de chaque nœud à la politique, d'après son dernier rapport dans un
# environnement. Écrit un tableau Markdown à l'écran et dans compliance.md.
# Usage : ci/compliance.sh <environnement>
set -eu
ENV="$1"

# Une requête PQL envoyée à OpenVoxDB (PuppetDB), depuis le serveur qui est sur son réseau
pql() {
  docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 \
    --data-urlencode "query=$1"
}

{
  echo "## Conformité à la politique, environnement \`$ENV\`"
  echo
  echo "| Nœud | Contrôle | Mode | État |"
  echo "|---|---|---|---|"
} > compliance.md

total=0
ok=0
for node in node1 web1; do
  # Le dernier rapport du nœud dans cet environnement
  report=$(pql "reports[hash] { certname = \"$node\" and environment = \"$ENV\"
    order by receive_time desc limit 1 }" | jq -r '.[0].hash // empty')
  if [ -z "$report" ]; then
    echo "| $node | (aucun rapport) | | ⚠️ lancez un passage d'agent |" >> compliance.md
    continue
  fi

  # Les contrôles appliqués au nœud : les classes Baseline:: de son catalogue
  controls=$(pql "resources[title] { certname = \"$node\" and type = \"Class\"
    and title ~ \"^Baseline::\" }" | jq -r '.[].title' | sort)

  # Les écarts du rapport : les événements des ressources que Puppet aurait changées
  # TODO : compléter le filtre pour ne garder que les écarts : les statuts
  # d'événement qui disent « à corriger » ou « échec » (tableau de 03.2)
  gaps=$(pql "events[containing_class] { report = \"$report\"
    and status ____ }" | jq -r '.[].containing_class' | sort -u)

  for c in $controls; do
    total=$((total + 1))
    # Le mode du contrôle sur ce nœud : audit si ses ressources ont noop => true
    tag=$(printf '%s' "$c" | tr 'A-Z' 'a-z')
    mode=$(pql "resources[parameters] { certname = \"$node\" and type != \"Class\"
      and tag = \"$tag\" }" | jq -r 'if any(.[]; .parameters.noop == true)
      then "audit" else "enforce" end')
    if printf '%s\n' "$gaps" | grep -qx "$c"; then
      echo "| $node | $c | $mode | ❌ écart |" >> compliance.md
    else
      ok=$((ok + 1))
      echo "| $node | $c | $mode | ✅ conforme |" >> compliance.md
    fi
  done
done

{
  echo
  if [ "$total" -gt 0 ]; then
    echo "**Conformité : $ok sur $total contrôles respectés ($((ok * 100 / total)) %).**"
  else
    echo "**Aucun contrôle mesuré.**"
  fi
} >> compliance.md
cat compliance.md
