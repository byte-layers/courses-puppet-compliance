# @summary Contrôle FS-01 : /etc/shadow n'est lisible que par root et le groupe shadow.
class baseline::shadow_permissions {
  file { '/etc/shadow':
    # TODO : owner root, group shadow
    # TODO : mode '0640' : lecture et écriture pour root, lecture pour shadow
    # TODO : noop, la même condition que dans ssh_root_login.pp
  }
}
