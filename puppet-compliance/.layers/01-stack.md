---
title: "01 - Lancer la pile et le parc hérité"
description: "Récupérer le kit, lancer le serveur OpenVox, OpenVoxDB, Puppetboard et deux nœuds, puis poser les écarts d'un parc hérité"
---

## 01.1 - Préparer l'atelier

Ouvrez ce lab avec l'extension byte_layers : le bouton **Ouvrir dans VSCode** de la page du lab,
ou **Open a Course from Git** dans le panneau byte_layers. VS Code ouvre le dossier du lab : vous
y trouvez ces étapes (`.layers/`) et le kit (`kit/`). Toutes les commandes partent de ce dossier,
où s'ouvre le terminal de l'extension.

Le kit de départ est dans `kit/start`. Il contient trois dossiers : `stack/` décrit la pile
Docker, un serveur Puppet, sa base de rapports et deux serveurs à gérer ; `control-repo/` contient
le code Puppet que vous allez compléter puis publier sur GitLab ; `challenge/` sert à la dernière
étape. Cette section est un **support** : rien à écrire.

Copiez le kit dans `atelier/`, votre dossier de travail. Git l'ignore : une mise à jour du lab ne
touchera pas à vos fichiers. Une seule fois : relancée, la copie créerait `atelier/start/`.

```exec
label: "Copier le kit dans atelier/"
---
cp -R kit/start atelier && ls atelier
```

La commande affiche les trois dossiers : `challenge`, `control-repo` et `stack`.

Dans la suite, les commandes qui entrent dans un dossier sont entre parenthèses, comme
`(cd atelier/stack && docker compose ps)`. Les parenthèses lancent la commande dans un
sous-shell : le terminal reste à la racine du lab, et la commande suivante part du même endroit
(sans elles, le `cd` resterait actif).

```verify
D=atelier
[ -f "$D/stack/compose.yml" ] || { echo "$D/stack/compose.yml est absent : copiez le kit (bloc ci-dessus), depuis le dossier du lab."; exit 1; }
[ -f "$D/control-repo/manifests/site.pp" ] || { echo "$D/control-repo/manifests/site.pp est absent : copiez le kit (bloc ci-dessus)."; exit 1; }
echo "Le kit est en place dans $D."
```

## 01.2 - Lancer la pile

La pile est celle du cours d'intro, réduite à deux nœuds. Le schéma montre qui parle à qui :

```mermaid
flowchart LR
  subgraph pile["Pile Docker layers-pcomp"]
    node1["node1<br/>rôle base"] -->|"catalogue, rapport"| server["Serveur OpenVox<br/>(puppet)"]
    web1["web1<br/>rôle web"] -->|"catalogue, rapport"| server
    server -->|"rapports, catalogues"| db["OpenVoxDB<br/>(PuppetDB)"]
    db --> pg[("PostgreSQL")]
    board["Puppetboard<br/>127.0.0.1:28189"] -->|"lit"| db
  end
```

Quatre différences avec le cours d'intro comptent pour la suite :

| Ce qui change | Pourquoi |
|---|---|
| le code Puppet **n'est pas monté** depuis votre poste | il arrive sur le serveur par un script de déploiement, le même que lancera le pipeline |
| chaque nœud reçoit un fichier `csr_attributes.yaml` | son **rôle** (`base` ou `web`) est écrit dans son certificat : la section suivante l'explique |
| les nœuds sont signés automatiquement | `server-init/10-autosign.sh` met `node1` et `web1` dans la liste d'autosignature |
| chaque nœud reçoit un `puppet.conf` qui fixe son nom (`certname`) | sans lui, le nom de l'agent prendrait le domaine DNS de l'hôte (`node1.openstacklocal` sur certains serveurs) et ne serait plus reconnu |

Lancez la pile. La première fois, Docker construit l'image des nœuds et télécharge celles du
serveur : comptez quelques minutes.

```exec
label: "Lancer la pile"
---
(cd atelier/stack && docker compose up -d --build --wait)
```

`--wait` rend la main quand chaque service est démarré, et quand ceux qui ont un *healthcheck*
le déclarent en bonne santé. Vérifiez l'état des six conteneurs :

```exec
label: "État des conteneurs"
---
(cd atelier/stack && docker compose ps --format 'table {{.Name}}\t{{.Status}}')
```

Le serveur, OpenVoxDB et PostgreSQL sont `healthy`, les trois autres `Up`. Ouvrez Puppetboard
sur [http://127.0.0.1:28189](http://127.0.0.1:28189) : il est vide, aucun agent n'a encore fait
de passage.

```verify
for c in layers-pcomp-server layers-pcomp-db layers-pcomp-board layers-pcomp-node1 layers-pcomp-web1; do
  s=$(docker inspect -f '{{.State.Status}}' "$c" 2>/dev/null || true)
  [ "$s" = "running" ] || { echo "Le conteneur $c ne tourne pas (état : ${s:-absent}) : relancez (cd atelier/stack && docker compose up -d --wait)."; exit 1; }
done
docker exec layers-pcomp-server curl -ksS https://puppet:8140/status/v1/simple 2>/dev/null | grep -qx running || { echo "Le serveur Puppet ne répond pas encore : attendez une minute et relancez la vérification."; exit 1; }
curl -s --max-time 5 http://127.0.0.1:28189/ >/dev/null || { echo "Puppetboard ne répond pas sur 127.0.0.1:28189 : regardez docker logs layers-pcomp-board."; exit 1; }
echo "La pile tourne : serveur, OpenVoxDB, Puppetboard et les deux nœuds."
```

## 01.3 - Poser les écarts d'un parc hérité

Un audit n'a d'intérêt que s'il trouve quelque chose. Le script `atelier/stack/legacy-drift.sh`
reproduit un parc **hérité**, configuré à la main avant l'arrivée de Puppet :

| Nœud | Écart posé | Le risque |
|---|---|---|
| `node1` | `PermitRootLogin yes` dans `/etc/ssh/sshd_config` | on peut se connecter en root par SSH, et tenter son mot de passe |
| `web1` | le paquet `vsftpd`, un serveur FTP | FTP transmet identifiants et fichiers en clair |
| `web1` | `/etc/shadow` en mode `0644` | les empreintes des mots de passe sont lisibles par tous les comptes |

Un quatrième écart existe sans script : Ubuntu règle `PASS_MAX_DAYS` à `99999` dans
`/etc/login.defs`, si bien qu'un mot de passe n'expire jamais. Les deux nœuds sont donc non
conformes **dès leur installation**, ce qui est fréquent : la configuration par défaut d'un
système n'est pas celle qu'exige une politique de sécurité.

Lancez le script. L'installation de `vsftpd` sur `web1` prend une à deux minutes :

```exec
label: "Poser les écarts hérités"
---
(cd atelier/stack && ./legacy-drift.sh)
```

La dernière ligne résume les écarts posés. Regardez-en un de près, la ligne SSH de `node1` :

```exec
label: "La ligne PermitRootLogin de node1"
---
docker exec layers-pcomp-node1 grep PermitRootLogin /etc/ssh/sshd_config
```

La première ligne affichée est `PermitRootLogin yes` ; la seconde est un commentaire d'Ubuntu, qui
commence par `#` suivi d'une espace. Gardez la première en tête : à l'étape 03, l'audit la
signalera sans la modifier.

```verify
docker exec layers-pcomp-node1 grep -q '^PermitRootLogin yes' /etc/ssh/sshd_config 2>/dev/null || { echo "node1 n'a pas PermitRootLogin yes : relancez (cd atelier/stack && ./legacy-drift.sh)."; exit 1; }
docker exec layers-pcomp-web1 dpkg -s vsftpd >/dev/null 2>&1 || { echo "vsftpd n'est pas installé sur web1 : relancez (cd atelier/stack && ./legacy-drift.sh)."; exit 1; }
m=$(docker exec layers-pcomp-web1 stat -c %a /etc/shadow 2>/dev/null)
[ "$m" = "644" ] || { echo "/etc/shadow de web1 est en $m, pas en 644 : relancez ./legacy-drift.sh dans stack/."; exit 1; }
echo "Le parc hérité est en place : trois écarts posés, plus PASS_MAX_DAYS par défaut."
```
