---
title: "05 - Appliquer la politique, rôle par rôle"
description: "Fusionner le passage du rôle web en enforce, observer une dérive corrigée au passage suivant, puis passer tout le parc en enforce, moins guidé"
---

Cette étape est **moins guidée** que les précédentes : vous refaites les gestes de l'étape 04,
et les consignes disent ce qu'il faut obtenir plus que la commande à taper.

## 05.1 - Fusionner : le rôle web est corrigé

Fusionnez la merge request `web-enforce` dans GitLab (**Merge**). Le pipeline de `main`
redéploie `production`, qui contient maintenant `data/roles/web.yaml`, puis fait passer les
agents **sans** `--noop`. Cette section est un **objectif**.

<!-- goal: deploy, observe, measure -->

Dans le journal du job `audit`, les lignes de `web1` ne finissent plus par `(noop)` : Puppet a
corrigé. Par exemple :

```text
Notice: /Stage[main]/Baseline::Shadow_permissions/File[/etc/shadow]/mode: mode changed '0644' to '0640'
Notice: /Stage[main]/Baseline::No_ftp_server/Package[vsftpd]/ensure: removed
```

Sur `node1`, toujours en `audit`, les lignes restent en `(noop)`. L'artefact `compliance.md` le
résume : quatre contrôles respectés sur `web1`, deux sur `node1`, soit
`Conformité : 6 sur 8 contrôles respectés (75 %).`

Mettez à jour votre clone local, qui n'a pas encore le commit de fusion :

```exec
label: "Revenir sur main et récupérer la fusion"
---
cd ~/byte-layers/puppet/compliance/control-repo && git switch main && git pull
```

```verify
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
docker exec layers-pcomp-server test -f /etc/puppetlabs/code/environments/production/data/roles/web.yaml || { echo "production n'a pas data/roles/web.yaml : la merge request est-elle fusionnée, et le pipeline de main passé ?"; exit 1; }
docker exec layers-pcomp-web1 sh -c "dpkg-query -W -f='\${Status}' vsftpd 2>/dev/null | grep -q 'install ok installed'" && { echo "vsftpd est encore installé sur web1 : le job audit de main a-t-il tourné après la fusion ?"; exit 1; }
m=$(docker exec layers-pcomp-web1 stat -c %a /etc/shadow)
[ "$m" = "640" ] || { echo "/etc/shadow de web1 est en $m, pas en 640 : relancez le pipeline de main."; exit 1; }
docker exec layers-pcomp-node1 grep -q '^PermitRootLogin yes' /etc/ssh/sshd_config || { echo "node1 a été corrigé alors que son rôle est encore en audit : vérifiez data/common.yaml."; exit 1; }
echo "web1 est corrigé, node1 reste audité : la politique s'applique rôle par rôle."
```

## 05.2 - Une dérive corrigée au passage suivant

Une politique appliquée ne reste pas appliquée d'elle-même : un administrateur pressé, un
paquet mal fait ou un script peuvent défaire une correction. C'est la **dérive**. Cette section
est un **objectif**.

<!-- goal: observe, measure -->

> 🧪 **Manip : défaire une correction, et la voir revenir**
>
> 1. Rouvrez `/etc/shadow` à tous sur `web1`, comme le ferait une erreur de manipulation.
> 2. Relancez le pipeline de `main` : **Build**, **Pipelines**, **Run pipeline**, branche `main`.
> 3. Dans le job `audit`, observez la ligne de `/etc/shadow`.

```exec
label: "Défaire la correction sur web1"
---
docker exec layers-pcomp-web1 chmod 0644 /etc/shadow
```

Attendez que le job `audit` soit vert, puis lisez son journal.

*Observé : dans le job `audit`, la ligne de `/etc/shadow` finit cette fois par `(corrective)`.*

```text
Notice: /Stage[main]/Baseline::Shadow_permissions/File[/etc/shadow]/mode: mode changed '0644' to '0640' (corrective)
```

Puppet marque **corrective** une correction de dérive : la valeur attendue n'a pas changé depuis
le passage précédent, c'est l'état réel qui s'en est écarté. La correction de 05.1, elle, n'était
pas marquée : avant elle, le fichier n'avait jamais été dans l'état voulu. `corrective` signale un
retour en arrière après un état conforme. La mesure de conformité reste
à 4 sur 4 pour `web1`, puisque l'écart est corrigé à la fin du passage.

OpenVoxDB garde la trace de chaque correction : un événement `success` par ressource corrigée.
Demandez-lui l'historique des corrections de la politique sur `web1` :

```exec
label: "L'historique des corrections sur web1"
---
docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode 'query=events[resource_title, old_value, new_value, timestamp] { certname = "web1" and status = "success" and containing_class ~ "^Baseline::" order by timestamp }'
```

`/etc/shadow` y apparaît deux fois, de `0644` à `0640` : à la fusion, puis après votre dérive.
Les rapports et les événements ont aussi un champ `corrective_change`, mais il reste à `null`
dans cette pile : OpenVoxDB ne le remplit pas, et c'est la ligne `(corrective)` du journal qui le dit.

Sur un vrai parc, l'agent passe tout seul toutes les 30 minutes (le service `puppet`), sans
attendre un pipeline. Compter ces corrections sur une semaine dit quelles machines dérivent, et à
quelle fréquence.

```verify
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
n=$(q 'events[timestamp] { certname = "web1" and status = "success" and resource_title = "/etc/shadow" }' | grep -o timestamp | wc -l)
[ "$n" -ge 2 ] || { echo "OpenVoxDB n'a qu'une correction de /etc/shadow sur web1 : défaites-la (chmod 0644), puis relancez le pipeline de main."; exit 1; }
m=$(docker exec layers-pcomp-web1 stat -c %a /etc/shadow)
[ "$m" = "640" ] || { echo "/etc/shadow de web1 est en $m : relancez le pipeline de main pour que l'agent le corrige."; exit 1; }
echo "La dérive sur web1 a été corrigée, et OpenVoxDB garde les deux corrections de /etc/shadow."
```

## 05.3 - Tout le parc en enforce

À vous de passer toute la politique en correction, avec le même circuit qu'à l'étape 04 : une
branche, une merge request dont vous lisez l'impact, puis la fusion. Cette section est un
**objectif**.

<!-- goal: configure, deploy, measure -->

Ce qu'il faut obtenir :

- une branche `all-enforce`, où `data/common.yaml` met `baseline::mode` à `enforce` ;
- une merge request dont le job `audit` montre, sur `node1`, ses deux écarts en mode `enforce` ;
- après la fusion, un pipeline de `main` dont l'artefact `compliance.md` finit par
  `Conformité : 8 sur 8 contrôles respectés (100 %).`

Le fichier `data/roles/web.yaml` devient redondant une fois `common.yaml` en `enforce` : vous
pouvez le garder, il dit explicitement que le rôle web est corrigé, ou le supprimer dans la même
branche. Les deux se défendent.

```hint
Les gestes de 04.5, dans l'ordre : `git switch -c all-enforce`, modifier `data/common.yaml`, `git add`, `git commit`, `git push -u origin all-enforce`, ouvrir la merge request, lire le job `audit`, fusionner, puis `git switch main && git pull`.
```

````solution
`data/common.yaml` :

```yaml
---
# La politique s'applique partout : chaque écart est corrigé.
baseline::mode: enforce
```
````

```verify
docker exec layers-pcomp-server grep -Eq '^baseline::mode: *enforce' /etc/puppetlabs/code/environments/production/data/common.yaml || { echo "Dans production, data/common.yaml n'est pas en enforce : la merge request all-enforce est-elle fusionnée, et le pipeline de main passé ?"; exit 1; }
out=$(cd ~/byte-layers/puppet/compliance/control-repo && ./ci/compliance.sh production 2>&1) || { echo "ci/compliance.sh échoue : $out"; exit 1; }
echo "$out" | grep -q '8 sur 8' || { echo "La conformité n'est pas complète : $(echo "$out" | tail -1). Relancez le pipeline de main, puis relisez le tableau."; exit 1; }
echo "Tout le parc respecte la politique : 8 contrôles sur 8."
```
