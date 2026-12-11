# @summary Contrôle SSH-01 : pas de connexion root en SSH.
#
# Le contrôle de référence : les trois autres suivent la même forme.
class baseline::ssh_root_login {
  file_line { 'sshd PermitRootLogin':
    path  => '/etc/ssh/sshd_config',
    line  => 'PermitRootLogin no',
    match => '^#?PermitRootLogin',
    noop  => $baseline::mode ? { 'audit' => true, default => undef },
  }
}
