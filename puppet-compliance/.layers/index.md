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
requires: "0.4.0"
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

<!-- Contrat seul : le texte du lab s'écrit après ce commit. Plan : lake/silver/2026-12-10-puppet-compliance/01-contract-proposal.md -->
