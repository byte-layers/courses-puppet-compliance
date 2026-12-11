# @summary Contrôle SVC-01 : pas de serveur FTP, qui transmet les mots de passe en clair.
class baseline::no_ftp_server {
  package { 'vsftpd':
    ensure => absent,
    noop   => $baseline::mode ? { 'audit' => true, default => undef },
  }
}
