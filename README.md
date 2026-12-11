# courses-puppet-compliance

Les contenus byte_layers sur la conformité avec Puppet (OpenVox), suite du cours
[Puppet — premiers pas](https://byte-layers.com/fr/labs/courses-puppet-intro/_intro).

- `puppet-compliance` : lab guidé, une demi-journée. Écrire une politique de sécurité en code Puppet,
  mesurer la conformité de deux nœuds en mode noop, puis la faire appliquer par une merge
  request et un pipeline GitLab CI ; un challenge court pour finir.

Un dossier par contenu ; chaque contenu a son `.layers/` (texte) et son `kit/` :

- `kit/start/` : ce que l'apprenant copie dans `~/byte-layers/puppet/compliance` — la pile Docker
  (`stack/`), le control-repo à compléter (`control-repo/`) et le patch du challenge (`challenge/`) ;
- `kit/solutions/NN/` : les fichiers complétés de l'étape NN, que citent les blocs `solution`.

Analyse et décisions : `lake/silver/2026-12-10-puppet-compliance` (hors dépôt).

Licence : CC BY-NC-SA 4.0.
