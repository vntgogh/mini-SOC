# Scénario APT : exfiltration de données via Caldera

**Statut :** infrastructure ajoutée, image Caldera à construire au premier
déploiement (`deploy.sh`). **Détection non implémentée** (hors périmètre pour
l'instant).

## Objectif
Rejouer une attaque de type APT où un poste interne compromis par phishing
exfiltre des données vers un serveur distant sur « Internet », en utilisant le
framework **MITRE Caldera** (ATT&CK) comme infrastructure de commande et
contrôle (C2).

## Acteurs et réseau
| Rôle | Nœud | Adresse labo | Adresse de gestion |
|---|---|---|---|
| Victime (phishing) | `host4` | 10.0.10.40 (VLAN 10) | 172.0.255.40 |
| Serveur C2 distant « Internet » | `attacker` | **203.0.113.50** | 172.0.255.53 |
| Passerelle / pare-feu | `firewall` (nftables) | 10.0.10.1 (eth1), 10.0.20.1 (eth2), **203.0.113.1 (eth3)** | 172.0.255.200 |

Le serveur `attacker` est relié **directement au pare-feu** (lien
point-à-point `firewall:eth3 ↔ attacker:eth1`, réseau `203.0.113.0/24`), ce qui
modélise un hôte « sur Internet » joignable via la passerelle. Les hôtes du
réseau entreprise ont une **route par défaut** vers `10.0.10.1`, ce qui leur
permet d'atteindre `203.0.113.50`.

> Le pare-feu applique une politique `drop` par défaut (`configs/firewall/nftables.conf`).
> Une règle `forward` autorise la sortie du réseau entreprise vers « Internet »
> (`eth1 → eth3`), ce qui laisse passer le téléchargement de la charge et
> l'exfiltration. Le blocage ciblé du serveur malveillant pourra être ajouté
> ultérieurement (volet détection/réponse).

## Chaîne ATT&CK simulée
| Étape | Tactique | Technique | Mise en œuvre |
|---|---|---|---|
| Livraison de la charge | Initial Access / Execution | T1105 Ingress Tool Transfer | `host4` télécharge l'agent Sandcat depuis le C2 (« malware » du phishing) |
| Prise de contact | Command and Control | T1071 / T1571 | l'agent balise vers `203.0.113.50:8888` |
| Découverte | Discovery | T1083 | recherche de fichiers sensibles |
| Mouvement latéral | Lateral Movement | T1021.004 (+ T1570) | pivot SSH vers `host1` (10.0.10.10) avec des identifiants volés (`labuser`) : transfert (`scp`) et lancement d'un **second agent Sandcat** → la compromission se propage |
| Collecte | Collection | T1005 / T1560 | archivage des données dans `/tmp/.cache-sys/loot.tar.gz` |
| Exfiltration | Exfiltration | T1041 | téléversement de l'archive vers le C2 |

Capacités et profil personnalisés : `configs/attaque/caldera/`
(profil d'adversaire « APT Exfiltration mini-SOC »,
id `33618d7f-ca6e-490c-87cb-4c767bd11304`).

## Déroulé
1. **Déployer le labo** (construit l'image Caldera au premier passage, build
   long, accès Internet requis) :
   ```bash
   ./deploy.sh
   ```
2. **Accéder à l'interface Caldera** (facultatif) : <http://172.0.255.53:8888>
   (identifiants par défaut de Caldera, mode `--insecure` : admin, admin).
3. **Préparer la victime** (télécharge et lance l'agent Sandcat sur `host4`) :
   ```bash
   ./scripts/attaque/apt-victim-setup.sh
   ```
   > Les fausses données sensibles (`/opt/donnees-sensibles`) sont générées
   > automatiquement au démarrage de **chaque** conteneur host (contenu factice
   > aléatoire et distinct par poste) : elles préexistent à la compromission.
4. **Lancer l'opération d'exfiltration** :
   ```bash
   ./scripts/attaque/apt-run.sh
   ```
   Le script crée une opération Caldera avec le profil ci-dessus, attend la
   fin, puis liste les fichiers reçus dans le répertoire d'exfiltration du C2.

## À vérifier après la première construction
L'image héberge **MITRE Caldera 5.3.0**, construite à partir d'une adaptation
autonome du Dockerfile officiel (variante `slim`). Points à confirmer une fois
l'image construite :
- chemin exact du répertoire d'exfiltration (`/tmp/caldera` ou
  `/usr/src/app/data/exfil`) ;
- valeur de la clé d'API « red » (`ADMIN123` par défaut dans
  `conf/default.yml` en mode `--insecure`) ;
- chargement des capacités/profil personnalisés depuis `/usr/src/app/data/`
  au démarrage ;
- points de terminaison `/file/download`, `/file/upload` et `/api/v2/*`.
