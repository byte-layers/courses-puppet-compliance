---
title: "Puppet : la conformité en code"
description: "Écrire une politique de sécurité en code Puppet, mesurer la conformité d'un parc en mode noop, puis la faire appliquer par une merge request et un pipeline GitLab CI"
tags:
  - puppet
  - openvox
  - compliance
  - gitlab
  - lab
difficulty: intermediate
duration: 240
introTitle: "Le lab"
requires: "0.4.0"
options:
  allowManualProgress: false
  autoCompleteOnNext: unverifiable
contract:
  goal: "Écrire une politique de sécurité en code Puppet, mesurer la conformité d'un parc sans le modifier (noop), puis faire appliquer la politique par une merge request et un pipeline GitLab CI."
  goal_verbs: [implement, configure, observe, measure, deploy]
  level: intermediate
  profile: learner
  knows: ["le cours Puppet — premiers pas : ressources, modules, classes paramétrées, serveur et agents, Hiera, rôles et profils (rappels courts dans le lab)", "git : branche, commit, push, remote", "GitLab CI : pipeline, stages, jobs, runners, tags, artefacts, merge request", "un compte gitlab.com (compte de formation remis par le formateur, ou le sien)", "bash et Docker Compose"]
  subject: ["politique en code", "contrôle", "conformité", "dérive", "mode audit / enforce", "noop", "métaparamètre noop", "rapport d'agent", "événement noop", "corrective_change", "PuppetDB", "PQL", "environnement Puppet par branche", "runner placé près de ce qu'il déploie", "puppetlabs-stdlib", "file_line"]
  scaffold: kit
  scaffold_reason: "Même parti pris que le cours d'intro : la pile, le control-repo, le pipeline et un contrôle complet (PermitRootLogin) sont fournis pour tenir en une demi-journée ; l'apprenant complète les trois autres contrôles, la requête de mesure et le passage en enforce, guidé par des TODO puis plus librement, et finit par un challenge court."
  exercise: fill-in
  delivery: platform
  validated_by: boris
  validated_on: 2026-12-11
---

Dans une entreprise, une **politique de sécurité** dit ce que chaque serveur doit respecter :
pas de connexion root en SSH, des mots de passe qui expirent, pas de service qui transmet en
clair. Écrite dans un document, elle vieillit et personne ne sait si le parc la respecte. Écrite
en **code Puppet**, elle devient vérifiable : le même code sert à **mesurer** l'écart, sans rien
toucher, puis à le **corriger**, et chaque changement de la politique passe par une **merge
request** et un **pipeline**. C'est ce qu'on appelle la *policy as code* et l'audit de
conformité continu.

Dans ce lab, vous écrivez une petite politique de quatre contrôles, vous mesurez la conformité
de deux serveurs hérités, puis vous la faites appliquer rôle par rôle depuis GitLab.

**Niveau** : vous avez suivi le cours [Puppet — premiers pas](https://byte-layers.com/fr/labs/courses-puppet-intro/_intro),
ou vous savez écrire une classe, lancer un agent sur un serveur Puppet et lire une donnée dans
Hiera ; chaque étape rappelle en deux lignes ce qu'elle réutilise (Hiera, rôles et profils,
trusted facts). Vous savez écrire un `.gitlab-ci.yml` et ouvrir une merge request, ce qu'enseigne
la stack [GitLab CI](https://byte-layers.com/fr/stacks/gitlab-ci) : le lab ne réexplique pas les
stages, les jobs ni les artefacts. Avoir enregistré un runner, comme dans le lab
[Un runner GitLab sur son poste](https://byte-layers.com/fr/labs/gitlab-runner-local), aide.

**Ce qu'il faut** :

| Outil | Pourquoi |
|---|---|
| bash : macOS, Linux, ou **WSL 2** sous Windows | les commandes du lab sont des commandes bash |
| **Docker** avec Compose v2, en mode standard (pas *rootless*) | les serveurs sont des conteneurs, et le runner GitLab utilise le socket Docker |
| 4 Go de mémoire libres pour Docker | le serveur Puppet et OpenVoxDB sont deux applications Java |
| `git`, `curl` et `jq` | publier le code, lire les réponses d'OpenVoxDB ; `jq` est livré avec macOS 15, à installer ailleurs (`sudo apt install jq`) |
| un compte **gitlab.com** | le compte de formation remis par le formateur, ou le vôtre ; les runners partagés de gitlab.com peuvent exiger un compte vérifié |

**Vos fichiers** vivent dans `atelier/`, à la racine du dossier que l'extension ouvre (git
l'ignore) : la pile Docker dans `stack/`, le code Puppet dans `control-repo/`, le dépôt que
vous publierez sur GitLab. Les conteneurs
s'appellent `layers-pcomp-…` et seul Puppetboard est publié, sur le port `28189` : la pile
peut tourner à côté de celle du cours d'intro. La dernière étape dit comment tout supprimer.

Chaque étape a ses **vérifications**, qui regardent l'état réel du serveur et des nœuds. Le
code à écrire est marqué « 🚧 À compléter » avec des `# TODO` ; un indice puis la solution sont
disponibles en dernier recours. L'étape 05 est moins guidée, et un **challenge** court clôt le
lab, avec le quiz.

## Le parcours

1. **Lancer la pile et le parc hérité** : le serveur, OpenVoxDB, Puppetboard, et deux nœuds
   qui arrivent avec des écarts.
2. **Écrire la politique en code** : un contrôle donné en référence, trois à compléter, tous
   en mode audit.
3. **Auditer sans rien changer** : les passages d'agent en mode noop, les écarts dans
   Puppetboard, puis un taux de conformité calculé par une requête PQL.
4. **Une branche, un environnement** : le dépôt sur gitlab.com, un runner à côté du serveur
   Puppet, et l'impact d'une merge request lu avant de fusionner.
5. **Appliquer la politique, rôle par rôle** : le rôle web d'abord, puis tout le parc, et une
   dérive corrigée seule.
6. **Challenge : une merge request bloquée** par le pipeline, à comprendre et à corriger.
