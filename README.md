# Projet mini-SOC 
Projet réalisé dans le cadre de l'UE SECRES (Master RESeaux : Internet, Cybersécurité, Cloud et Automatisation, 2026-2027), dédié à la conception et au développement d’un mini-SOC.

**Auteurs** : Matthieu Dartois, Ines Harraoui, Loïc Huang, Qinghui Lin

**Objectifs** : Construire un SOC avec collecte de logs, détection d'incidents, dashboards

**Outils** : Wazuh/Elastic, Suricata, Docker, Linux

**Erreur aux déploiement (SELinux)**
Il est possible qu'une erreur "*Permission Denied*" soit levée lors de la génération des certificats Wazuh ou du déploiement Containerlab, quand un conteneur lit les fichiers montés depuis *configs/*. Cette erreur dépend de l'environnement d'exécution du projet et du mode de SELinux. Si vous n'êtes pas sous WSL (Windows), ***assurez-vous que SELinux n'est pas en mode "Enforcing"***, ou relabellisez les fichiers de *configs/* pour les rendre accessibles aux conteneurs :
```
chcon -R -t container_file_t configs/
```
