# Rôle « base » : un serveur sans service particulier, soumis à la politique de sécurité.
class role::base {
  include profile::compliance
}
