# Chaque nœud reçoit la classe de son rôle. Le rôle vient du certificat (trusted fact pp_role) :
# un nœud ne peut pas se déclarer d'un autre rôle pour échapper à la politique.
node default {
  include "role::${trusted['extensions']['pp_role']}"
}
