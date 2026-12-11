---
title: "02 - Écrire la politique en code"
description: "Lire le contrôle de référence (file_line, métaparamètre noop, mode lu dans Hiera), compléter les trois autres contrôles, puis déployer l'environnement production"
---

## 02.1 - Le control-repo, rôles et profils

Le dossier `control-repo/` est un **control-repo** : le dépôt qui décrit tout un environnement
Puppet, code et données. C'est lui que vous publierez sur GitLab. Cette section est un
**support** : vous lisez, vous n'écrivez rien. Affichez son arborescence :

```exec
label: "Arborescence du control-repo"
---
(cd atelier/control-repo && find . -type f -not -path './.git/*' | sort)
```

| Morceau | Rôle |
|---|---|
| `find . -type f` | liste tous les fichiers, dans les sous-dossiers aussi |
| `-not -path './.git/*'` | écarte le dossier `.git`, s'il existe déjà |
| `\| sort` | trie la liste par ordre alphabétique |

> ℹ️ **Rappel : rôles et profils.** Un **profil** assemble des ressources ou des modules pour
> une fonction technique (`profile::web` installe nginx). Un **rôle** assemble des profils pour
> décrire un type de serveur (`role::web`), et chaque nœud a un seul rôle. Le cours d'intro le
> montre au chapitre 7.

Le code se répartit ainsi :

| Fichier | Ce qu'il fait |
|---|---|
| `manifests/site.pp` | donne à chaque nœud la classe de son rôle : `include "role::${trusted['extensions']['pp_role']}"` |
| `site-modules/role/` | `role::base` inclut la politique ; `role::web` inclut la politique et `profile::web` |
| `site-modules/profile/` | `profile::compliance` inclut le module `baseline` ; `profile::web` installe nginx |
| `site-modules/baseline/` | **la politique** : une classe principale et un contrôle par classe |
| `hiera.yaml` et `data/` | les données, dont le mode de la politique |
| `Puppetfile` | les modules du Forge, ici `puppetlabs-stdlib` |
| `ci/` et `.gitlab-ci.yml` | les scripts de déploiement et d'audit, et le pipeline qui les lance (étape 04) |

Le rôle d'un nœud vient de `$trusted['extensions']['pp_role']`, une **extension de son
certificat**. Le nœud l'a demandée par son fichier `csr_attributes.yaml`, et le serveur l'a
gravée en signant le certificat. Un fact ordinaire, lui, est envoyé par le nœud à chaque
passage, et quiconque est root sur le nœud peut le modifier. Pour une politique de sécurité, la
différence compte : un serveur compromis ne peut pas se déclarer d'un autre rôle pour échapper
aux contrôles. Vérifiez le rôle gravé dans le certificat de `web1` :

```exec
label: "Le rôle dans le certificat de web1"
---
docker exec layers-pcomp-web1 sh -c 'puppet ssl bootstrap >/dev/null 2>&1; puppet ssl show 2>/dev/null | grep -A1 "Puppet Node Role Name"'
```

> 📖 [Extensions de certificat et trusted facts](https://www.puppet.com/docs/puppet/8/ssl_attributes_extensions.html)

`puppet ssl bootstrap` demande son certificat au serveur s'il n'est pas encore là ; `puppet ssl show`
l'affiche, et `grep -A1` garde la ligne de l'extension et la suivante. La commande affiche deux lignes :

```text
            Puppet Node Role Name: 
                ..web
```

`Puppet Node Role Name` est le nom qu'OpenSSL donne à l'extension `pp_role`. Sa valeur est `web` ;
les deux points qui la précèdent sont deux octets d'encodage, qu'OpenSSL affiche tels quels.

## 02.2 - Le contrôle de référence : pas de root en SSH

Un **contrôle** est une exigence de la politique, vérifiable sur une machine. Chacun vit dans sa
propre classe, ce qui permettra de mesurer la conformité contrôle par contrôle. Le premier est
fourni complet :

`site-modules/baseline/manifests/ssh_root_login.pp` :

```puppet
# @summary Contrôle SSH-01 : pas de connexion root en SSH.
#
# Le contrôle de référence : les trois autres suivent la même forme.
class baseline::ssh_root_login {
  file_line { 'sshd PermitRootLogin':
    path  => '/etc/ssh/sshd_config',
    line  => 'PermitRootLogin no',
    match => '^#?PermitRootLogin',
    noop  => $baseline::noop,
  }
}
```

| Attribut | Rôle |
|---|---|
| `file_line` | une ressource du module **stdlib** : elle garantit qu'**une ligne** est présente dans un fichier, sans gérer le reste du fichier |
| `path` | le fichier visé |
| `line` | la ligne voulue, exactement |
| `match` | une expression régulière : la ligne qui la vérifie est **remplacée** par `line`  ; elle trouve ici `PermitRootLogin yes`, et couvrirait aussi la ligne commentée d'Ubuntu `#PermitRootLogin prohibit-password` si elle était encore là |
| `noop` | un **métaparamètre**, accepté par toute ressource : à `true`, Puppet compare l'état réel à l'état voulu et **signale** l'écart, sans le corriger |

`noop` reçoit `$baseline::noop`, une variable calculée dans la classe principale du module, à partir
de son paramètre `mode` :

`site-modules/baseline/manifests/init.pp` :

```puppet
class baseline (
  Enum['audit', 'enforce'] $mode = 'audit',
) {
  $noop = $mode ? { 'audit' => true, default => undef }

  contain baseline::ssh_root_login
  contain baseline::password_max_days
  contain baseline::shadow_permissions
  contain baseline::no_ftp_server
}
```

`$noop` est un **sélecteur** : il vaut `true` en mode `audit`, et `undef`, « pas de valeur », sinon.
Pourquoi pas `false` ? Un `noop => false` écrit sur une ressource passe **devant** l'option
`--noop` de l'agent : la ressource serait corrigée même lors d'un passage lancé en `--noop`. Avec
`undef`, la ressource suit le réglage de l'agent, et l'étape 04 en a besoin. Le sélecteur est
calculé ici, une seule fois, et pas dans chaque ressource : `puppet-lint` refuse un sélecteur à
l'intérieur d'une ressource (`selector_inside_resource`).

> ℹ️ **Rappel : Hiera et les paramètres de classe.** Quand une classe a un paramètre, Puppet
> cherche d'abord la clé `<classe>::<paramètre>` dans Hiera. Ici, `baseline::mode` dans
> `data/common.yaml` vaut `audit` ; `Enum['audit', 'enforce']` refuse toute autre valeur.

Le mode est donc une **donnée**, pas du code : passer un rôle en correction se fera par une
ligne de Hiera, relue dans une merge request, sans toucher aux contrôles.

> ⚖️ Un vrai durcissement SSH recharge aussi le service `ssh` quand `sshd_config` change
> (`notify => Service['ssh']`). Le lab s'en passe pour rester sur la mesure de conformité ;
> sur un parc réel, sans rechargement, la ligne corrigée n'agit qu'au redémarrage suivant.

## 02.3 - Les trois autres contrôles

À vous d'écrire les trois contrôles restants, sur le modèle du contrôle de référence. Cette
section est un **objectif**.

<!-- goal: implement -->

Le premier suit la même forme : une ligne dans un fichier. Ouvrez
`atelier/control-repo/site-modules/baseline/manifests/password_max_days.pp` et remplacez chaque `TODO`
par l'attribut qu'il décrit.

🚧 **À compléter** : `atelier/control-repo/site-modules/baseline/manifests/password_max_days.pp`

```puppet
# @summary Contrôle PWD-01 : un mot de passe expire au plus tard après 365 jours.
class baseline::password_max_days {
  file_line { 'login.defs PASS_MAX_DAYS':
    # TODO : path, le fichier /etc/login.defs
    # TODO : line, la ligne voulue : PASS_MAX_DAYS 365
    # TODO : match, l'expression qui trouve la ligne actuelle : ^PASS_MAX_DAYS
    # TODO : noop, la même condition que dans ssh_root_login.pp
  }
}
```

📖 [stdlib : file_line](https://github.com/puppetlabs/puppetlabs-stdlib/blob/main/REFERENCE.md#file_line)

```hint
Recopiez les quatre attributs de `ssh_root_login.pp` et changez les valeurs : `path => '/etc/login.defs'`, `line => 'PASS_MAX_DAYS 365'`, `match => '^PASS_MAX_DAYS'`. Le `noop` est identique.
```

````solution
`atelier/control-repo/site-modules/baseline/manifests/password_max_days.pp` :

```puppet
# @summary Contrôle PWD-01 : un mot de passe expire au plus tard après 365 jours.
class baseline::password_max_days {
  file_line { 'login.defs PASS_MAX_DAYS':
    path  => '/etc/login.defs',
    line  => 'PASS_MAX_DAYS 365',
    match => '^PASS_MAX_DAYS',
    noop  => $baseline::noop,
  }
}
```
````

> ⚖️ `PASS_MAX_DAYS` ne vaut que pour les comptes **créés ensuite** : un compte existant garde sa
> durée, que l'on règle avec `chage -M` ou l'attribut `password_max_age` de la ressource `user`.
> Ce contrôle vérifie donc un réglage du système, pas l'expiration réelle de chaque compte.

Le deuxième porte sur les **droits** d'un fichier : une ressource `file`, que vous connaissez,
sans contenu, seulement son propriétaire, son groupe et son mode.

🚧 **À compléter** : `atelier/control-repo/site-modules/baseline/manifests/shadow_permissions.pp`

```puppet
# @summary Contrôle FS-01 : /etc/shadow n'est lisible que par root et le groupe shadow.
class baseline::shadow_permissions {
  file { '/etc/shadow':
    # TODO : owner root, group shadow
    # TODO : mode '0640' : lecture et écriture pour root, lecture pour shadow
    # TODO : noop, la même condition que dans ssh_root_login.pp
  }
}
```

📖 [Type file : owner, group, mode](https://www.puppet.com/docs/puppet/8/types/file.html#file-attribute-mode)

```hint
Trois attributs plus `noop` : `owner => 'root'`, `group => 'shadow'`, `mode => '0640'`. Le mode s'écrit entre guillemets, avec son zéro initial.
```

````solution
`atelier/control-repo/site-modules/baseline/manifests/shadow_permissions.pp` :

```puppet
# @summary Contrôle FS-01 : /etc/shadow n'est lisible que par root et le groupe shadow.
class baseline::shadow_permissions {
  file { '/etc/shadow':
    owner => 'root',
    group => 'shadow',
    mode  => '0640',
    noop  => $baseline::noop,
  }
}
```
````

Le dernier exige l'**absence** d'un paquet : vous écrivez la ressource entière, en choisissant
vous-même le type et la valeur de `ensure` dans la documentation.

🚧 **À compléter** : `atelier/control-repo/site-modules/baseline/manifests/no_ftp_server.pp`

```puppet
# @summary Contrôle SVC-01 : pas de serveur FTP, qui transmet les mots de passe en clair.
class baseline::no_ftp_server {
  # TODO : le paquet vsftpd ne doit pas être installé
  # TODO : avec le même noop que les autres contrôles
}
```

📖 [Type package : ensure](https://www.puppet.com/docs/puppet/8/types/package.html#package-attribute-ensure)

```hint
Une ressource `package { 'vsftpd': ... }` avec deux attributs : `ensure`, dont la page du 📖 liste les valeurs (celle qui désinstalle est `absent`), et le `noop` des autres contrôles.
```

````solution
`atelier/control-repo/site-modules/baseline/manifests/no_ftp_server.pp` :

```puppet
# @summary Contrôle SVC-01 : pas de serveur FTP, qui transmet les mots de passe en clair.
class baseline::no_ftp_server {
  package { 'vsftpd':
    ensure => absent,
    noop   => $baseline::noop,
  }
}
```
````

```verify
D=atelier/control-repo/site-modules/baseline/manifests
for f in password_max_days shadow_permissions no_ftp_server; do
  [ -f "$D/$f.pp" ] || { echo "$D/$f.pp est absent."; exit 1; }
  if grep -q 'TODO' "$D/$f.pp"; then echo "Il reste un TODO dans $f.pp."; exit 1; fi
  grep -q 'noop' "$D/$f.pp" || { echo "$f.pp n'a pas d'attribut noop : sans lui, le contrôle corrigerait dès l'audit."; exit 1; }
done
grep -Eq "PASS_MAX_DAYS[[:space:]]+365" "$D/password_max_days.pp" || { echo "password_max_days.pp : la ligne voulue est PASS_MAX_DAYS 365."; exit 1; }
grep -Eq "mode *=> *['\"]0640['\"]" "$D/shadow_permissions.pp" || { echo "shadow_permissions.pp : le mode attendu est '0640', entre guillemets."; exit 1; }
grep -Eq "ensure *=> *['\"]?(absent|purged)" "$D/no_ftp_server.pp" || { echo "no_ftp_server.pp : vsftpd doit être absent (ensure => absent)."; exit 1; }
out=$(cd "$D/../../.." && COPYFILE_DISABLE=1 tar cf - . 2>/dev/null | docker exec -i layers-pcomp-server sh -c 'rm -rf /tmp/chk && mkdir /tmp/chk && tar xf - -C /tmp/chk 2>/dev/null && find /tmp/chk/manifests /tmp/chk/site-modules -name "*.pp" ! -name "._*" -exec puppet parser validate {} +' 2>&1) || { echo "Le serveur refuse la syntaxe : $out"; exit 1; }
echo "Les trois contrôles sont écrits, et leur syntaxe est valide."
```

## 02.4 - Déployer l'environnement production

Le code est écrit sur votre poste ; le serveur Puppet ne le voit pas encore. Le script
`ci/deploy-env.sh` le copie sur le serveur comme un **environnement** Puppet, un dossier de
`/etc/puppetlabs/code/environments/` avec son code, ses données et ses modules. Cette section
est un **support** : lisez le script avant de le lancer.

```exec
label: "Lire ci/deploy-env.sh"
---
cat atelier/control-repo/ci/deploy-env.sh
```

| Ligne | Rôle |
|---|---|
| `rm -rf "$DIR"`, puis `mkdir -p` | efface l'ancienne version de l'environnement, et crée le dossier parent s'il manque |
| `docker cp . "$SERVER:$DIR"` | copie le dépôt dans le conteneur du serveur |
| `r10k puppetfile install` | installe dans `modules/` ce que liste le `Puppetfile`, ici stdlib |
| `chown -R puppet:puppet` | rend les fichiers au compte du serveur Puppet |

Le pipeline de l'étape 04 lancera ce même script : il ne fait rien de plus que vous. Déployez
l'environnement `production`, celui que les agents demandent par défaut :

```exec
label: "Déployer l'environnement production"
---
(cd atelier/control-repo && ./ci/deploy-env.sh production)
```

La dernière ligne confirme le déploiement, après celles de r10k.

```verify
E=/etc/puppetlabs/code/environments/production
docker exec layers-pcomp-server test -f "$E/site-modules/baseline/manifests/no_ftp_server.pp" || { echo "L'environnement production n'est pas sur le serveur : lancez (cd atelier/control-repo && ./ci/deploy-env.sh production)."; exit 1; }
docker exec layers-pcomp-server grep -q TODO "$E/site-modules/baseline/manifests/password_max_days.pp" && { echo "Le serveur a une version avec des TODO : redéployez après avoir complété les contrôles."; exit 1; }
docker exec layers-pcomp-server test -d "$E/modules/stdlib" || { echo "stdlib n'est pas installé dans production/modules : r10k a-t-il pu joindre forge.puppet.com ?"; exit 1; }
echo "L'environnement production est déployé, avec stdlib."
```
