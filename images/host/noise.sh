#!/bin/bash
# Génération de bruit « légitime » sur les postes de travail de l'entreprise.
#
# Exécuté périodiquement par cron (en tant que labuser) pour simuler l'activité
# normale d'un utilisateur et fournir un fond réaliste au SOC : le trafic
# d'attaque ne doit pas être le SEUL trafic observé. Le mouvement latéral de
# l'attaque (SSH labuser entre postes) se « fond » ainsi dans ce bruit — d'où
# l'intérêt de la corrélation pour distinguer la campagne réelle.
#
# Actions possibles (pondérées), après un délai aléatoire de 2 à 10 s :
#   - ne rien faire (inactivité) ;
#   - créer un fichier de travail (HORS répertoires surveillés par la FIM) ;
#   - analyser le système de fichiers (activité de lecture) ;
#   - se connecter en SSH à un autre poste + échanger un fichier (échec d'auth
#     occasionnel avec de mauvais identifiants) ;
#   - émettre une requête Internet/intranet (navigation, recherche, courrier,
#     téléchargement de taille variable).
#
# Conçu discret et borné (délais d'attente courts). AUCUNE action malveillante,
# aucun fichier créé dans un répertoire surveillé : laboratoire isolé.
set -u
export PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

SELF_IP=$(ip -4 addr show dev eth1 2>/dev/null | awk '/inet /{print $2}' | cut -d/ -f1)
ALL_HOSTS="10.0.10.10 10.0.10.20 10.0.10.30 10.0.10.40"
WORKDIR="$HOME/travail"
mkdir -p "$WORKDIR" 2>/dev/null

# Liste des autres postes (on s'exclut soi-même).
peers=""
for h in $ALL_HOSTS; do [ "$h" != "$SELF_IP" ] && peers="$peers $h"; done

rand_peer() { set -- $peers; eval "echo \${$(( RANDOM % $# + 1 ))}"; }

SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=4"

# Délai aléatoire initial (2 à 10 s) : désynchronise les postes.
sleep $(( RANDOM % 9 + 2 ))

action=$(( RANDOM % 100 ))

if [ "$action" -lt 35 ]; then
    : # 35 % : inactivité

elif [ "$action" -lt 55 ]; then
    # 20 % : création d'un fichier de travail (répertoire NON surveillé)
    echo "Compte-rendu factice du $(date) sur $(hostname)." \
        > "$WORKDIR/note_$(date +%H%M%S)_$RANDOM.txt" 2>/dev/null

elif [ "$action" -lt 70 ]; then
    # 15 % : analyse du système de fichiers (lecture)
    ls -laR "$HOME" >/dev/null 2>&1
    find "$HOME" /tmp -maxdepth 2 -type f >/dev/null 2>&1
    du -sh "$HOME" >/dev/null 2>&1

elif [ "$action" -lt 85 ]; then
    # 15 % : SSH vers un autre poste + échange de fichier
    peer=$(rand_peer)
    if [ $(( RANDOM % 5 )) -eq 0 ]; then
        # 1 fois sur 5 : mauvais identifiants -> échec d'authentification (auth.log)
        sshpass -p "mauvais-mdp-$RANDOM" ssh $SSH_OPTS labuser@"$peer" 'true' >/dev/null 2>&1
    else
        # Identifiants corrects : brève session + envoi d'un petit fichier
        f="$WORKDIR/partage_$RANDOM.txt"
        echo "donnees de travail $(date)" > "$f" 2>/dev/null
        sshpass -p labpass ssh $SSH_OPTS labuser@"$peer" 'hostname; uptime' >/dev/null 2>&1
        sshpass -p labpass scp $SSH_OPTS "$f" labuser@"$peer":/home/labuser/ >/dev/null 2>&1
        rm -f "$f" 2>/dev/null
    fi

else
    # 15 % : requête Internet / intranet
    case $(( RANDOM % 4 )) in
        0) curl -s -m 4 "http://www.google.com/search?q=rapport+trimestriel" -o /dev/null 2>&1 ;; # recherche (DNS -> échec rapide)
        1) curl -s -m 4 "http://intranet.entreprise.local/accueil" -o /dev/null 2>&1 ;;           # intranet (DNS -> échec)
        2) curl -s -m 4 "http://203.0.113.50:8888/" -o /dev/null 2>&1 ;;                           # navigation Internet (trafic réel, bruit bas niveau)
        3) curl -s -m 4 --range 0-$(( RANDOM % 4096 )) "http://203.0.113.50:8888/" -o /dev/null 2>&1 ;; # téléchargement de taille variable
    esac
fi

exit 0
