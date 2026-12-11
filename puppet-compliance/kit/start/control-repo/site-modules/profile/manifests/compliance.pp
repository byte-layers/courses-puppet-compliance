# La politique de sécurité de l'entreprise, appliquée à tous les rôles.
# Son mode (audit ou enforce) vient de Hiera : clé baseline::mode.
class profile::compliance {
  include baseline
}
