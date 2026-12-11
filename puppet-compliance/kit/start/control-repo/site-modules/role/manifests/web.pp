# Rôle « web » : la politique de sécurité, plus un serveur web.
class role::web {
  include profile::compliance
  include profile::web
}
