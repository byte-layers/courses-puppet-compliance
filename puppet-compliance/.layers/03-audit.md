---
title: "03 - Auditer sans rien changer (noop)"
description: "Faire passer les agents en mode audit, constater que rien ne change, lire les écarts dans Puppetboard, puis calculer un taux de conformité par une requête PQL"
---

## 03.1 - Un passage d'agent en mode audit

La politique est déployée, en mode `audit`. Faites passer l'agent sur chaque nœud : le script
`ci/run-agents.sh` lance `puppet agent --test` sur `node1` puis sur `web1`, dans
l'environnement demandé. Cette section est un **objectif**.

<!-- goal: observe -->

```exec
label: "Passage des agents, environnement production"
---
cd ~/byte-layers/puppet/compliance/control-repo && ./ci/run-agents.sh production
```

Le premier passage de chaque nœud commence par télécharger stdlib (des lignes
`/File[/opt/puppetlabs/puppet/cache/lib/…]`) : c'est le **pluginsync**, qui copie sur l'agent le
code Ruby des modules, dont le type `file_line`. Viennent ensuite les contrôles. Sur `node1` :

```text
Notice: /Stage[main]/Baseline::Ssh_root_login/File_line[sshd PermitRootLogin]/ensure: created (noop)
Notice: /Stage[main]/Baseline::Password_max_days/File_line[login.defs PASS_MAX_DAYS]/ensure: created (noop)
```

Chaque ligne nomme le contrôle (`Baseline::Ssh_root_login`), la ressource, ce que Puppet
**aurait** fait, et finit par `(noop)` : rien n'a été modifié. Sur `web1`, quatre lignes de ce
genre : les deux mêmes, plus `/etc/shadow` (`mode changed '0644' to '0640' (noop)`) et
`vsftpd` (`ensure: removed (noop)`). Sur `web1` seulement, nginx est installé pour de bon :
`profile::web` n'a pas de mode audit, il fait partie du rôle, pas de la politique.

Le passage n'a pas reçu l'option `--noop` : c'est le métaparamètre `noop` de chaque ressource
qui empêche la correction. L'option globale `puppet agent --noop` existe aussi, et vous la
retrouverez à l'étape 04 : elle met en noop toute ressource qui n'a pas son propre `noop`, d'où
le `undef` du mode `enforce` vu à l'étape 02.

> 🧪 **Manip : l'audit n'a rien touché**
>
> 1. Relisez la ligne SSH de `node1`, comme à l'étape 01.
> 2. Observez qu'elle n'a pas changé.

```exec
label: "La ligne PermitRootLogin de node1, après l'audit"
---
docker exec layers-pcomp-node1 grep PermitRootLogin /etc/ssh/sshd_config
```

*Observé : toujours `PermitRootLogin yes`. L'audit a mesuré l'écart, il ne l'a pas corrigé.*

```verify
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
for n in node1 web1; do
  r=$(q "reports[noop_pending] { certname = \"$n\" and environment = \"production\" order by receive_time desc limit 1 }" 2>/dev/null)
  echo "$r" | grep -q 'noop_pending' || { echo "Aucun rapport de $n dans OpenVoxDB : lancez ./ci/run-agents.sh production depuis control-repo/."; exit 1; }
  echo "$r" | grep -q '"noop_pending":true' || { echo "Le dernier rapport de $n ne montre aucun écart en attente : la politique est-elle bien en mode audit, et le parc hérité posé (étape 01) ?"; exit 1; }
done
docker exec layers-pcomp-node1 grep -q '^PermitRootLogin yes' /etc/ssh/sshd_config || { echo "node1 n'a plus PermitRootLogin yes : un contrôle a corrigé au lieu d'auditer. Vérifiez le noop de ssh_root_login.pp et baseline::mode dans data/common.yaml."; exit 1; }
echo "Les deux nœuds ont un rapport d'audit avec des écarts en attente, et rien n'a été modifié."
```

## 03.2 - Lire les écarts dans Puppetboard

Chaque passage envoie un **rapport** au serveur, qui le range dans **OpenVoxDB**, l'édition
open source de PuppetDB. Puppetboard est une interface web qui lit OpenVoxDB. Ouvrez
[http://127.0.0.1:28189](http://127.0.0.1:28189). Cette section est un **objectif** : vous
regardez et vous interprétez.

<!-- goal: observe -->

La page d'accueil compte les nœuds par état. `node1` est classé en **noop** : son dernier passage
n'a rien changé, mais il a trouvé des ressources à corriger. `web1` est classé en **changed** : son
passage a installé nginx, et il a aussi trouvé quatre écarts. Cliquez sur `web1`, puis
sur son dernier rapport : la liste des **événements** montre, ressource par ressource, la valeur
actuelle, la valeur attendue et le statut `noop`.

| Dans le rapport | Ce que c'est |
|---|---|
| un **événement** | une ressource que le passage a changée, ou aurait changée |
| statut `noop` | l'écart est constaté, pas corrigé |
| statut `success` | l'écart a été corrigé pendant ce passage |
| statut `failure` | Puppet a essayé, et échoué |
| `noop_pending` | le rapport contient au moins un événement `noop` |

Une ressource déjà conforme ne produit **aucun** événement : un nœud conforme a un rapport sans
événement.

```acknowledge
J'ai ouvert le dernier rapport de web1 dans Puppetboard : quatre événements noop pour la politique, deux événements success pour nginx.
```

## 03.3 - Mesurer la conformité avec PQL

Puppetboard montre les écarts nœud par nœud. Pour **mesurer**, il faut compter : quels
contrôles sont respectés, sur quels nœuds, et quelle part du total. OpenVoxDB répond à des
requêtes en **PQL** (Puppet Query Language). Cette section est un **objectif**.

<!-- goal: implement, measure -->

Une requête PQL nomme une **entité**, les champs voulus entre crochets, puis un filtre entre
accolades :

```text
reports[certname, noop_pending] { environment = "production" }
```

| Entité | Ce qu'elle contient |
|---|---|
| `reports` | un rapport par passage d'agent |
| `events` | les événements d'un rapport, avec leur `status` et leur `containing_class` (la classe du contrôle) |
| `resources` | les ressources du dernier catalogue de chaque nœud, dont ses classes |

Essayez-la : OpenVoxDB n'est joignable que depuis le réseau de la pile, la commande passe donc
par le conteneur du serveur.

```exec
label: "Une première requête PQL"
---
docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode 'query=reports[certname, noop_pending] { environment = "production" order by receive_time desc limit 2 }'
```

| Morceau | Rôle |
|---|---|
| `curl -G … --data-urlencode 'query=…'` | envoie la requête dans l'adresse, encodée |
| `http://openvoxdb:8080/pdb/query/v4` | le point d'entrée PQL d'OpenVoxDB, en HTTP sur le réseau interne |
| `order by receive_time desc limit 2` | les deux rapports les plus récents |

La réponse est un tableau JSON, un objet par rapport. Le script `ci/compliance.sh` enchaîne
trois requêtes par nœud : son dernier rapport dans l'environnement, les classes `Baseline::` de
son catalogue (les contrôles qui s'appliquent à lui), puis les **écarts** de ce rapport. Un
contrôle est conforme si sa classe n'a aucun écart. La troisième requête est à compléter :

🚧 **À compléter** : dans `control-repo/ci/compliance.sh`, le filtre de la requête des écarts

```sh
  # Les écarts du rapport : les événements des ressources que Puppet aurait changées
  # TODO : compléter le filtre pour ne garder que les écarts : les statuts
  # d'événement qui disent « à corriger » ou « échec » (tableau de 03.2)
  gaps=$(pql "events[containing_class] { report = \"$report\"
    and status ____ }" | jq -r '.[].containing_class' | sort -u)
```

Les guillemets de la requête sont précédés d'une barre oblique inverse (`\"`), parce que la
requête entière est déjà entre guillemets pour le shell.

📖 [PQL : opérateurs, dont in](https://www.puppet.com/docs/puppetdb/8/api/query/v4/pql.html#operators) · [L'entité events](https://www.puppet.com/docs/puppetdb/8/api/query/v4/events.html)

```hint
Les deux statuts sont `noop` et `failure`. L'opérateur `in` compare un champ à une liste entre crochets : `status in [\"noop\", \"failure\"]`, avec les guillemets échappés comme dans le reste de la requête.
```

````solution
`ci/compliance.sh` :

```sh
  gaps=$(pql "events[containing_class] { report = \"$report\"
    and status in [\"noop\", \"failure\"] }" | jq -r '.[].containing_class' | sort -u)
```
````

Lancez la mesure sur l'environnement `production` :

```exec
label: "Mesurer la conformité"
---
cd ~/byte-layers/puppet/compliance/control-repo && ./ci/compliance.sh production
```

Le script affiche un tableau Markdown, qu'il écrit aussi dans `compliance.md` : le pipeline le
gardera comme artefact. La colonne **Mode** dit si le contrôle corrige ou se contente de mesurer
sur ce nœud ; tous sont encore en `audit`. Le début du tableau ressemble à ceci :

```text
| Nœud | Contrôle | Mode | État |
|---|---|---|---|
| node1 | Baseline::No_ftp_server | audit | ✅ conforme |
| node1 | Baseline::Password_max_days | audit | ❌ écart |
| node1 | Baseline::Shadow_permissions | audit | ✅ conforme |
| node1 | Baseline::Ssh_root_login | audit | ❌ écart |
```

Avec le parc hérité, la dernière ligne du tableau donne le taux de conformité :

```text
**Conformité : 2 sur 8 contrôles respectés (25 %).**
```

Les deux contrôles respectés sont sur `node1` : `vsftpd` n'y a jamais été installé, et son
`/etc/shadow` a gardé le mode d'Ubuntu, `0640`. Les six écarts sont ceux du tableau de
l'étape 01, plus `PASS_MAX_DAYS` sur les deux nœuds.

Cette mesure ne vaut que ce que vaut la politique : ce qu'aucun contrôle ne déclare n'est ni
audité ni compté. Un taux de 100 % dit « conforme aux quatre contrôles écrits », pas « sûr ».

```verify
F=~/byte-layers/puppet/compliance/control-repo/ci/compliance.sh
grep -q '____' "$F" && { echo "Il reste ____ dans ci/compliance.sh : complétez le filtre des écarts."; exit 1; }
grep -q 'TODO' "$F" && { echo "Il reste un TODO dans ci/compliance.sh."; exit 1; }
out=$(cd ~/byte-layers/puppet/compliance/control-repo && ./ci/compliance.sh production 2>&1) || { echo "ci/compliance.sh échoue : $out"; exit 1; }
echo "$out" | grep -q 'sur 8' || { echo "La mesure ne compte pas 8 contrôles (4 par nœud) : $(echo "$out" | tail -1)"; exit 1; }
n=$(echo "$out" | grep -c '❌')
[ "$n" -ge 6 ] || { echo "La mesure ne trouve que $n écart(s), il en faut au moins 6 avec le parc hérité : le filtre garde-t-il bien noop et failure ?"; exit 1; }
echo "La mesure fonctionne : $(echo "$out" | tail -1 | tr -d '*')"
```
