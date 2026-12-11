# @summary Contrôle PWD-01 : un mot de passe expire au plus tard après 365 jours.
class baseline::password_max_days {
  file_line { 'login.defs PASS_MAX_DAYS':
    path  => '/etc/login.defs',
    line  => 'PASS_MAX_DAYS 365',
    match => '^PASS_MAX_DAYS',
    noop  => $baseline::mode ? { 'audit' => true, default => undef },
  }
}
