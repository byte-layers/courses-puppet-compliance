# @summary Contrôle PWD-01 : un mot de passe expire au plus tard après 365 jours.
class baseline::password_max_days {
  file_line { 'login.defs PASS_MAX_DAYS':
    # TODO : path, le fichier /etc/login.defs
    # TODO : line, la ligne voulue : PASS_MAX_DAYS 365
    # TODO : match, l'expression qui trouve la ligne actuelle : ^PASS_MAX_DAYS
    # TODO : noop, la même condition que dans ssh_root_login.pp
  }
}
