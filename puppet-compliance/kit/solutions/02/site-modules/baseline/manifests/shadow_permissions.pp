# @summary Contrôle FS-01 : /etc/shadow n'est lisible que par root et le groupe shadow.
class baseline::shadow_permissions {
  file { '/etc/shadow':
    owner => 'root',
    group => 'shadow',
    mode  => '0640',
    noop  => $baseline::mode ? { 'audit' => true, default => undef },
  }
}
