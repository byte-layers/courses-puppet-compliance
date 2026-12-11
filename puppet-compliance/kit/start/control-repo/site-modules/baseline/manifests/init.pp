# @summary La politique de sécurité de base : quatre contrôles inspirés du CIS Ubuntu 24.04.
#
# @param mode
#   audit : chaque contrôle constate l'écart sans rien changer (noop) ;
#   enforce : chaque contrôle corrige l'écart.
class baseline (
  Enum['audit', 'enforce'] $mode = 'audit',
) {
  contain baseline::ssh_root_login
  contain baseline::password_max_days
  contain baseline::shadow_permissions
  contain baseline::no_ftp_server
}
