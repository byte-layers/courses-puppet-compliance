---
title: "04 - Une branche, un environnement : le pipeline"
description: "Publier le control-repo sur gitlab.com, placer un runner à côté du serveur Puppet, puis lire l'impact d'une merge request avant de la fusionner"
---

## 04.1 - Publier le control-repo sur gitlab.com

Jusqu'ici, vous avez déployé et audité depuis votre poste. Une politique de sécurité ne peut pas
dépendre du poste de quelqu'un : chaque changement doit être **versionné**, **relu**, puis
appliqué toujours de la même façon. C'est le rôle de Git, des merge requests et du pipeline.
Cette section est un **objectif**.

<!-- goal: configure -->

Sur [gitlab.com](https://gitlab.com/), créez un projet vide : **New project**, **Create blank
project**, nom `puppet-compliance`, visibilité au choix, et **décochez** *Initialize repository
with a README* : votre dépôt local apportera le premier commit. Notez l'adresse SSH du projet,
de la forme `git@gitlab.com:<votre-espace>/puppet-compliance.git`.

Faites du control-repo un dépôt Git, avec un premier commit :

```exec
label: "Initialiser le dépôt et faire le premier commit"
---
(cd atelier/control-repo && git init -b main && git add . && git commit -m "Politique de sécurité : quatre contrôles en mode audit")
```

Le fichier `.gitignore` du kit écarte `modules/`, que r10k recrée, `compliance.md`, que le
pipeline produit, et `.deployed-by`, que `ci/deploy-env.sh` écrit pour noter qui a déployé.

Reliez le dépôt au projet, puis poussez. Remplacez l'adresse par celle de votre projet avant de
lancer la commande :

```exec
label: "Ajouter le dépôt distant et pousser main"
---
(cd atelier/control-repo && git remote add origin git@gitlab.com:votre-espace/puppet-compliance.git && git push -u origin main)
```

Le push déclenche un premier pipeline. Ouvrez **Build**, **Pipelines** : le job `validate` passe,
mais `deploy` et `audit` restent **en attente** (*pending*), avec le message *This job is stuck
because you don't have any active runners online … with any of these tags assigned to them:
puppet*. La section suivante explique pourquoi.

```verify
D=atelier/control-repo
[ -d "$D/.git" ] || { echo "$D n'est pas encore un dépôt git : lancez la commande git init … git commit (sans elle, git remonte au dépôt du lab qui l'entoure)."; exit 1; }
git -C "$D" rev-parse --verify -q main >/dev/null || { echo "Le control-repo n'a pas de branche main avec un commit : lancez la commande git init … git commit."; exit 1; }
u=$(git -C "$D" remote get-url origin 2>/dev/null) || { echo "Le dépôt n'a pas de remote origin : lancez git remote add origin <adresse de votre projet>."; exit 1; }
case "$u" in *votre-espace*) echo "La remote origin pointe encore sur l'adresse d'exemple ($u) : git remote set-url origin <adresse de votre projet>."; exit 1 ;; esac
git -C "$D" ls-remote --exit-code origin main >/dev/null 2>&1 || { echo "main n'est pas sur $u : relancez git push -u origin main, et vérifiez votre clé SSH."; exit 1; }
echo "Le control-repo est publié sur $u."
```

## 04.2 - Pourquoi un runner à côté du serveur Puppet

Ouvrez `.gitlab-ci.yml`. Le pipeline compte trois jobs, et ils n'ont pas les mêmes besoins.
Cette section est un **support** : vous lisez, vous n'écrivez rien.

| Job | Ce qu'il fait | Ce dont il a besoin |
|---|---|---|
| `validate` | `puppet parser validate` et `puppet-lint` | le code, rien d'autre |
| `deploy` | `ci/deploy-env.sh`, comme à l'étape 02 | atteindre le **serveur Puppet** |
| `audit` | `ci/run-agents.sh` puis `ci/compliance.sh`, comme à l'étape 03 | atteindre le **serveur** et les **nœuds** |

`validate` tourne sur n'importe quel runner, par exemple les **runners partagés** de gitlab.com.
Mais un runner partagé tourne chez GitLab, sur Internet : il ne voit ni votre serveur Puppet ni
vos nœuds, qui sont dans le Docker de votre poste. `deploy` et `audit` portent donc le tag
`puppet` (dans le modèle `.near-puppet`), et un job taggé ne part que sur un runner qui porte ce
tag. Vous allez faire tourner ce runner **à côté** du serveur Puppet :

```mermaid
flowchart LR
  gitlab["gitlab.com"]
  shared["Runner partagé<br/>(chez GitLab)"]
  subgraph poste["Votre poste"]
    runner["Runner tag puppet"]
    subgraph pile["Pile layers-pcomp"]
      server["Serveur Puppet"]
      nodes["node1, web1"]
    end
  end
  shared -->|"demande les jobs non taggés"| gitlab
  runner -->|"demande les jobs taggés puppet"| gitlab
  runner -->|"docker cp, docker exec"| server
  runner -->|"docker exec"| nodes
```

C'est le runner qui contacte GitLab, jamais l'inverse : votre poste n'ouvre aucun port. En
entreprise, on place de la même façon un runner **dans la zone d'administration**, là où il
atteint ce qu'il déploie. Deux autres organisations existent, et le lab ne les suit pas :

| Organisation | Ce qu'elle change |
|---|---|
| exposer le serveur Puppet sur Internet pour les runners partagés | à éviter : le serveur Puppet distribue toute la configuration du parc |
| le **modèle pull** : la CI valide seulement, et le serveur va lui-même chercher chaque branche avec r10k (par une tâche planifiée ou un webhook) | le serveur n'est jamais joint de l'extérieur, mais le pipeline ne voit plus le résultat des agents : plus de rapport d'impact dans la merge request |

> 💡 **Remarque.** Le runner pilote les conteneurs par le **socket Docker** de votre poste, monté
> dans chaque job : c'est un accès root à Docker. Acceptable pour un lab sur votre poste, à
> éviter sur un runner partagé entre équipes. Le bit [Régler un runner : config.toml, réseau,
> cache, Docker](https://byte-layers.com/fr/bits/runner-configuration) détaille ce choix.

```acknowledge
J'ai compris pourquoi deploy et audit ne tournent que sur un runner taggé puppet, placé à côté du serveur.
```

## 04.3 - Lancer et enregistrer le runner

Le runner tourne dans un conteneur, comme dans le lab [Un runner GitLab sur son
poste](https://byte-layers.com/fr/labs/gitlab-runner-local). Cette section est un **objectif**.

<!-- goal: configure -->

Lancez le conteneur du runner, avec le socket Docker de votre poste :

```exec
label: "Lancer le conteneur du runner"
---
docker run -d --name layers-pcomp-runner --restart unless-stopped -v /var/run/docker.sock:/var/run/docker.sock -v layers-pcomp-runner-config:/etc/gitlab-runner gitlab/gitlab-runner:v18.11.4
```

| Morceau | Rôle |
|---|---|
| `-v /var/run/docker.sock:/var/run/docker.sock` | donne au runner l'accès au Docker de votre poste, pour lancer les conteneurs des jobs |
| `-v layers-pcomp-runner-config:/etc/gitlab-runner` | garde sa configuration dans un volume, s'il redémarre |

Créez ensuite le runner côté GitLab. Dans votre projet, ouvrez **Settings**, **CI/CD**,
**Runners**, puis **Create project runner** :

| Champ | Valeur |
|---|---|
| **Tags** | `puppet` |
| **Run untagged jobs** | décoché : `validate` reste aux runners partagés |
| **Runner description** | `à côté de la pile Puppet` |

Cliquez sur **Create runner**, puis copiez le jeton `glrt-…` de la page *Register runner*.
Enregistrez le conteneur : collez le jeton quand `Jeton :` apparaît, puis Entrée.

```exec
label: "Enregistrer le runner"
---
printf 'Jeton : '; stty -echo 2>/dev/null; read -r T; stty echo 2>/dev/null; echo; docker exec layers-pcomp-runner gitlab-runner register --non-interactive --url https://gitlab.com --token "$T" --executor docker --docker-image docker:28-cli --docker-volumes /var/run/docker.sock:/var/run/docker.sock; unset T
```

| Morceau | Rôle |
|---|---|
| `printf 'Jeton : '` puis `read -r T` | demande le jeton et le range dans la variable `T`, hors de l'historique du terminal |
| `stty -echo` … `stty echo` | masque la saisie, puis la réaffiche ; `2>/dev/null` cache l'erreur si le terminal ne le permet pas |
| `gitlab-runner register --non-interactive` | enregistre le runner sans poser de question, avec les options qui suivent |
| `--url https://gitlab.com --token "$T"` | le GitLab à contacter, et le jeton du runner créé |
| `--executor docker` | chaque job tourne dans un conteneur neuf |
| `unset T` | efface le jeton de la mémoire du terminal |

Par rapport au lab sur le runner local, deux options changent :

| Option | Pourquoi |
|---|---|
| `--docker-image docker:28-cli` | l'image par défaut des jobs, avec le client `docker` |
| `--docker-volumes /var/run/docker.sock:/var/run/docker.sock` | monte le socket dans **chaque job** : `docker cp` et `docker exec` y pilotent la pile |

La commande finit par `Runner registered successfully`.

```verify
L=$(docker exec layers-pcomp-runner gitlab-runner list 2>&1 | sed 's/\x1b\[[0-9;]*m//g')
[ -n "$L" ] || { echo "Le conteneur layers-pcomp-runner ne répond pas : docker start layers-pcomp-runner."; exit 1; }
echo "$L" | grep -q 'Executor=docker' || { echo "Aucun runner n'est enregistré : relancez la commande d'enregistrement avec le jeton glrt-."; exit 1; }
docker exec layers-pcomp-runner grep -q '/var/run/docker.sock:/var/run/docker.sock' /etc/gitlab-runner/config.toml || { echo "Le runner ne monte pas le socket Docker dans les jobs : supprimez-le sur GitLab, puis réenregistrez-le avec --docker-volumes."; exit 1; }
docker exec layers-pcomp-runner gitlab-runner verify 2>&1 | grep -q 'is valid' || { echo "GitLab refuse le jeton du runner : recréez le runner sur GitLab et réenregistrez-le."; exit 1; }
echo "Le runner est enregistré, avec le socket Docker monté dans les jobs."
```

## 04.4 - Le pipeline de main : déployer et auditer production

Les jobs en attente partent dès que le runner est en ligne. Ouvrez le pipeline de `main`. Cette
section est un **objectif** : vous regardez ce que fait le pipeline et vous l'interprétez.

<!-- goal: deploy, observe -->

Le bloc `workflow:rules` du `.gitlab-ci.yml` fixe deux variables selon la branche :

| Branche | `PUPPET_ENV` | `AGENT_FLAGS` | Ce que font les agents |
|---|---|---|---|
| `main` | `production` | (vide) | appliquent le catalogue : chaque contrôle suit son mode |
| une autre | le nom de la branche, `-` remplacé par `_` | `--noop` | **ne changent rien**, quel que soit le mode |

Puppet n'accepte dans un nom d'environnement que des minuscules, des chiffres et `_` : d'où le
`tr '-' '_'` du `before_script`. Dans le job `audit`, vous retrouvez les lignes `(noop)` de
l'étape 03, puis le tableau de conformité. Ouvrez l'artefact `compliance.md` (**Job artifacts**,
**Browse**) : c'est la **preuve** de l'audit, datée et rattachée au commit qui l'a produite.

Un job resté longtemps en attente sans runner finit par échouer (*stuck*) : relancez-le avec
**Retry**, ou relancez tout le pipeline par **Run pipeline** sur `main`. Si un job échoue pour une
autre raison, lisez son journal : un message `Cannot connect to the Docker daemon` indique
que le socket n'est pas monté dans les jobs (revoir 04.3), un `No such container:
layers-pcomp-server` que la pile n'est pas lancée.

```acknowledge
J'ai ouvert l'artefact compliance.md du pipeline de main et lu son taux de conformité, le même qu'à l'étape 03.
```

```verify
by=$(docker exec layers-pcomp-server cat /etc/puppetlabs/code/environments/production/.deployed-by 2>/dev/null)
case "$by" in
  *gitlab.com*) ;;
  *) echo "production a été déployé par « ${by:-personne} », pas par un pipeline gitlab.com : le job deploy de main a-t-il tourné ?"; exit 1 ;;
esac
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
q 'reports[certname] { environment = "production" order by receive_time desc limit 2 }' | grep -q certname || { echo "Aucun rapport dans production : le job audit de main a-t-il tourné ?"; exit 1; }
echo "Le pipeline de main a tourné sur votre runner et produit des rapports dans production."
```

## 04.5 - Lire l'impact d'une merge request avant de fusionner

Passer le rôle web en correction est un changement de **données** : un fichier
`data/roles/web.yaml`, que lit le niveau « Données propres à un rôle » de `hiera.yaml`. Avant de
le fusionner, vous voulez savoir ce qu'il changera sur le parc. Cette section est un
**objectif**.

<!-- goal: configure, deploy, observe -->

Créez une branche :

```exec
label: "Créer la branche web-enforce"
---
(cd atelier/control-repo && git switch -c web-enforce)
```

🚧 **À compléter** : créez `atelier/control-repo/data/roles/web.yaml`

```yaml
---
# Le rôle web passe en enforce : ses nœuds sont corrigés.
# TODO : la clé du mode de la politique, avec la valeur enforce
```

> ℹ️ **Rappel : la hiérarchie.** `hiera.yaml` cherche une clé dans
> `nodes/<certname>.yaml`, puis `roles/<pp_role>.yaml`, puis `common.yaml`. Le premier fichier
> qui la contient gagne : `web1` lira `enforce` dans `roles/web.yaml`, `node1` garde `audit` de
> `common.yaml`.

📖 [Hiera : la hiérarchie](https://www.puppet.com/docs/puppet/8/hiera_config_yaml_5.html#configuring_a_hierarchy)

```hint
La clé est celle de `data/common.yaml` : `baseline::mode: enforce`.
```

````solution
`atelier/control-repo/data/roles/web.yaml` :

```yaml
---
# Le rôle web passe en enforce : ses nœuds sont corrigés.
baseline::mode: enforce
```
````

Commitez le fichier, puis poussez la branche pour que GitLab lance son pipeline :

```exec
label: "Commiter et pousser web-enforce"
---
(cd atelier/control-repo && git add data/roles/web.yaml && git commit -m "Rôle web : politique en enforce" && git push -u origin web-enforce)
```

La sortie du push propose un lien *To create a merge request for web-enforce* : ouvrez-le et
créez la merge request vers `main`. Le pipeline que montre la merge request est celui de la branche
(les règles du `workflow` ne créent pas de pipeline de merge request à part) : il déploie l'environnement `web_enforce` sur le
serveur, à côté de `production`, puis fait passer les agents **dans cet environnement**, avec
`--noop`. Dans le tableau du job `audit`, la colonne **Mode** donne la réponse : sur `web1`,
chaque écart est en mode `enforce`, il **sera corrigé** à la fusion ; sur `node1`, les écarts
restent en `audit`. Rien n'a encore changé sur les nœuds.

```text
| web1 | Baseline::Shadow_permissions | enforce | ❌ écart |
| node1 | Baseline::Ssh_root_login | audit | ❌ écart |
```

C'est l'intérêt d'**un environnement par branche** : la merge request montre son effet sur le
vrai parc, avant qu'un relecteur ne l'approuve.

```verify
F=atelier/control-repo/data/roles/web.yaml
[ -f "$F" ] || { echo "data/roles/web.yaml est absent."; exit 1; }
grep -q TODO "$F" && { echo "Il reste un TODO dans data/roles/web.yaml."; exit 1; }
grep -Eq '^baseline::mode: *enforce' "$F" || { echo "data/roles/web.yaml doit contenir baseline::mode: enforce."; exit 1; }
docker exec layers-pcomp-server test -f /etc/puppetlabs/code/environments/web_enforce/data/roles/web.yaml || { echo "L'environnement web_enforce n'est pas sur le serveur : le pipeline de la branche a-t-il passé le job deploy ?"; exit 1; }
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
q 'reports[noop] { certname = "web1" and environment = "web_enforce" }' | grep -q '"noop":true' || { echo "Aucun rapport noop de web1 dans web_enforce : le job audit de la branche a-t-il tourné ?"; exit 1; }
docker exec layers-pcomp-web1 sh -c "dpkg-query -W -f='\${Status}' vsftpd 2>/dev/null | grep -q 'install ok installed'" || { echo "vsftpd a disparu de web1 : la branche a corrigé au lieu d'auditer. Le job audit doit passer --noop hors de main."; exit 1; }
echo "La branche a son environnement, auditée en noop : web1 sera corrigé à la fusion."
```
