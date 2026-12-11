---
title: "06 - Challenge : une merge request bloquée"
description: "Une merge request réinstalle vsftpd pour l'équipe web : le pipeline la bloque. Comprendre pourquoi, la corriger, puis le quiz, le récap et le nettoyage"
---

## 06.1 - Le cahier des charges

L'équipe web demande un dépôt de fichiers pour ses graphistes. Un collègue propose une merge
request qui ajoute un serveur FTP, `vsftpd`, au profil web. Le patch est dans le kit :
`challenge/ftp-upload.patch`. Cette section est un **objectif**, en autonomie.

<!-- goal: deploy, observe -->

Appliquez-le sur une branche à son nom, puis poussez-la :

```exec
label: "Appliquer le patch sur la branche ftp-upload"
---
cd ~/byte-layers/puppet/compliance/control-repo && git switch main && git pull && git switch -c ftp-upload && git apply ../challenge/ftp-upload.patch && git commit -am "profile::web : dépôt FTP pour les graphistes" && git push -u origin ftp-upload
```

Ouvrez la merge request vers `main`. Son pipeline **échoue** au job `audit`.

**Ce qu'il faut rendre** :

1. Lire le journal du job `audit` et trouver le message qui bloque.
2. Expliquer, en une phrase, pourquoi le serveur Puppet refuse ce catalogue.
3. Corriger `site-modules/profile/manifests/web.pp` sur la branche `ftp-upload` pour que son
   pipeline passe **sans** affaiblir la politique, et répondre au besoin de l'équipe web autrement.

**Contraintes** : `site-modules/baseline/` ne change pas, et `vsftpd` reste interdit.

Le résultat attendu est un pipeline vert sur la branche, dont l'artefact `compliance.md` ne
montre aucun échec, et un catalogue de `web1` sans `vsftpd` installé.

**Ce qu'il faut savoir** :
[l'unicité des ressources dans un catalogue](https://www.puppet.com/docs/puppet/8/lang_resources.html#lang_resource_uniqueness) ·
[SFTP, le transfert de fichiers par SSH](https://manpages.ubuntu.com/manpages/noble/man1/sftp.1.html)

```hint
Le message contient `Duplicate declaration: Package[vsftpd] is already declared`. Un catalogue ne peut déclarer qu'une fois une même ressource (même type, même titre) : `baseline::no_ftp_server` la déclare déjà, avec `ensure => absent`. Le serveur refuse donc de compiler le catalogue de `web1`, et l'agent échoue.
```

```hint
Retirez le bloc `package { 'vsftpd': … }` de `profile/manifests/web.pp`, commitez et poussez sur `ftp-upload`. Pour le besoin de l'équipe web, le serveur SSH déjà présent sur `web1` offre SFTP : des comptes dédiés suffisent, sans service en clair.
```

````solution
`site-modules/profile/manifests/web.pp` :

```puppet
# Un serveur web nginx, installé et démarré.
class profile::web {
  package { 'nginx':
    ensure => installed,
  }

  service { 'nginx':
    ensure  => running,
    enable  => true,
    require => Package['nginx'],
  }
}
```

Le serveur refuse le catalogue parce que `Package[vsftpd]` y serait déclaré deux fois, par
`baseline::no_ftp_server` et par `profile::web`. Pour l'équipe web, SFTP passe par le serveur
SSH déjà installé.
````

```verify
D=~/byte-layers/puppet/compliance/control-repo
git -C "$D" diff --quiet main ftp-upload -- site-modules/baseline 2>/dev/null || { echo "La branche ftp-upload modifie site-modules/baseline : la politique ne doit pas changer."; exit 1; }
git -C "$D" show ftp-upload:site-modules/profile/manifests/web.pp 2>/dev/null | grep -q vsftpd && { echo "profile::web déclare encore vsftpd sur la branche ftp-upload."; exit 1; }
E=/etc/puppetlabs/code/environments/ftp_upload
docker exec layers-pcomp-server test -d "$E" || { echo "L'environnement ftp_upload n'est pas sur le serveur : poussez la branche, et attendez le job deploy."; exit 1; }
docker exec layers-pcomp-server grep -q vsftpd "$E/site-modules/profile/manifests/web.pp" && { echo "Le serveur a encore la version avec vsftpd : poussez la correction et attendez le pipeline."; exit 1; }
q() { docker exec layers-pcomp-server curl -sS -G http://openvoxdb:8080/pdb/query/v4 --data-urlencode "query=$1"; }
s=$(q 'reports[status] { certname = "web1" and environment = "ftp_upload" order by receive_time desc limit 1 }')
echo "$s" | grep -q '"status"' || { echo "Aucun rapport de web1 dans ftp_upload : le job audit de la branche a-t-il tourné après la correction ?"; exit 1; }
echo "$s" | grep -q '"status":"failed"' && { echo "Le dernier passage de web1 dans ftp_upload a échoué : relancez le pipeline de la branche après la correction."; exit 1; }
echo "La merge request passe sans affaiblir la politique : vsftpd reste interdit."
```

Notez votre explication du refus dans la description de la merge request, pour le relecteur :
le quiz de la fin y revient.

```acknowledge
J'ai écrit dans la merge request pourquoi le serveur refusait le catalogue de web1.
```

## 06.2 - Ce que le pipeline a protégé

Le refus ne vient pas d'une règle écrite dans le pipeline : il vient de Puppet, qui interdit
deux déclarations d'une même ressource. La politique et le profil web étaient incompatibles, et
la merge request l'a montré **avant** la fusion, sur le vrai parc. Sans environnement par
branche, le conflit aurait cassé `main`, et avec lui les passages d'agent de tout le parc.

Cette protection a une limite : le même collègue aurait pu modifier `baseline::no_ftp_server`
pour autoriser `vsftpd`, et le pipeline serait passé. Sur GitLab, on la ferme par l'organisation :
un fichier `CODEOWNERS` qui exige l'approbation de l'équipe sécurité pour tout changement de
`site-modules/baseline/` (l'approbation obligatoire demande GitLab Premium ou Ultimate ; sur
l'offre gratuite, le fichier affiche seulement les propriétaires), et une branche `main` protégée
qui refuse les pushs directs.

> 📖 [GitLab : CODEOWNERS](https://docs.gitlab.com/user/project/codeowners/) ·
> [Branches protégées](https://docs.gitlab.com/user/project/repository/branches/protected/)

```quiz
title: La conformité en code — validation
tracksProgress: true
submitMode: last-only
questions:
  - prompt: "Une ressource porte `noop => true`. Que fait l'agent quand son état réel diffère de l'état voulu ?"
    answers:
      - "Il signale l'écart dans son rapport, sans le corriger"
      - "Il corrige l'écart, puis le signale"
      - "Il ignore la ressource"
    correct: 1
    explanation: |
      `noop` compare et rapporte, sans rien modifier : l'événement a le statut `noop`.
  - prompt: "Pourquoi le rôle d'un nœud vient-il d'une extension de son certificat (`pp_role`) plutôt que d'un fact ordinaire ?"
    answers:
      - "Les facts ordinaires ne sont pas lisibles dans site.pp"
      - "Un fact ordinaire est envoyé par le nœud, et root peut le modifier sur le nœud ; l'extension est gravée à la signature du certificat"
      - "Hiera ne sait pas lire les facts ordinaires"
    correct: 2
    explanation: |
      Un serveur compromis pourrait changer un fact pour se déclarer d'un rôle moins contrôlé ; son certificat, lui, ne change pas sans le serveur.
  - prompt: "Pourquoi les jobs `deploy` et `audit` portent-ils le tag `puppet` ?"
    answers:
      - "Pour tourner plus vite que validate"
      - "Parce que GitLab exige un tag pour tout job qui utilise Docker"
      - "Pour ne tourner que sur un runner qui atteint le serveur Puppet et les nœuds"
    correct: 3
    explanation: |
      Un runner partagé de gitlab.com ne voit pas la pile ; seul le runner placé à côté d'elle peut lancer `docker cp` et `docker exec`.
  - prompt: "Sur une branche autre que main, pourquoi le pipeline lance-t-il les agents avec `--noop` ?"
    answers:
      - "Pour montrer l'effet de la branche sur le vrai parc, sans rien changer avant la fusion"
      - "Parce que l'environnement d'une branche ne peut pas corriger"
      - "Pour économiser du temps de calcul"
    correct: 1
    explanation: |
      `--noop` met en noop toute ressource sans noop propre, donc aussi les contrôles en `enforce` (leur noop vaut undef) : le rapport dit ce que la fusion changera.
  - prompt: "Une ligne de l'agent finit par `(corrective)`. Qu'est-ce que cela indique ?"
    answers:
      - "Le code Puppet a changé depuis le passage précédent"
      - "Puppet a remis une ressource dans l'état voulu après qu'elle a dérivé"
      - "Le passage a échoué puis a été relancé"
    correct: 2
    explanation: |
      Une correction est dite corrective quand la valeur attendue n'a pas changé, mais que l'état réel s'en est écarté.
  - prompt: "Pourquoi la merge request `ftp-upload` échoue-t-elle ?"
    answers:
      - "puppet-lint refuse le mot vsftpd"
      - "Le runner n'a pas les droits pour installer un paquet"
      - "`Package[vsftpd]` serait déclaré deux fois dans le catalogue de web1"
    correct: 3
    explanation: |
      Une ressource est unique dans un catalogue : `baseline::no_ftp_server` la déclare déjà, avec `ensure => absent`.
```

## 06.3 - Nettoyer

Arrêtez la pile et supprimez ses volumes, puis le runner et son volume :

```exec
label: "Supprimer la pile et le runner"
---
cd ~/byte-layers/puppet/compliance/stack && docker compose down -v && docker rm -f layers-pcomp-runner && docker volume rm layers-pcomp-runner-config
```

Sur gitlab.com, supprimez le runner du projet (**Settings**, **CI/CD**, **Runners**), puis le
projet s'il ne vous sert plus. Vos fichiers restent dans `~/byte-layers/puppet/compliance` ;
supprimez le dossier `~/byte-layers/puppet` si vous n'en avez plus besoin.

## Récap

- Une **politique en code** est un ensemble de contrôles, une classe chacun ; son mode
  (`audit` ou `enforce`) est une donnée Hiera, qui se change rôle par rôle.
- Le métaparamètre **`noop`** mesure sans corriger ; les **rapports** rangés dans OpenVoxDB, lus
  par Puppetboard ou par **PQL**, donnent la conformité contrôle par contrôle.
- **Une branche, un environnement** : le pipeline déploie chaque branche et l'audite en
  `--noop`, pour lire l'impact d'une merge request sur le vrai parc avant de la fusionner.
- Le runner qui déploie vit **à côté** de ce qu'il déploie ; les jobs qui n'ont besoin que du
  code tournent ailleurs.
- `(corrective)` signale une dérive corrigée, et OpenVoxDB garde chaque correction comme un
  événement `success` ; l'unicité des ressources et la
  relecture des merge requests protègent la politique.
