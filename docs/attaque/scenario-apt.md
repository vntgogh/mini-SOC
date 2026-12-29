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
| Élévation de privilèges | Privilege Escalation | T1548.003 | abus d'une config sudo permissive (`NOPASSWD`) pour obtenir root — requis par l'agent pivoté (`labuser`) ; détectée via sudo (règle 100070). L'agent initial sur `host4` est déjà root et saute l'étape |
| Persistance | Persistence | T1053.003 | dépôt d'une tâche cron (`/etc/cron.d/system-update`) relançant l'agent — détectée en FIM (règle 100050) |
| Mouvement latéral | Lateral Movement | T1021.004 (+ T1570) | pivot SSH vers `host1` (10.0.10.10) avec des identifiants volés (`labuser`) : transfert (`scp`) et lancement d'un **second agent Sandcat** → la compromission se propage. Le second agent (sur `host1`) n'effectue pas d'auto-pivot vers lui-même |
| Évasion des défenses | Defense Evasion | T1562.001 | altération de la config de l'agent Wazuh (FIM → règle 100060) puis arrêt brutal de l'agent → silence détecté (règle 100061). Le réseau reste surveillé par Suricata |
| Collecte | Collection | T1005 / T1560 | archivage des données dans `/tmp/.cache-sys/loot.tar.gz` |
| Exfiltration | Exfiltration | T1041 | téléversement de l'archive vers le C2 |

Capacités et profil personnalisés : `configs/attaque/caldera/`
(profil d'adversaire « APT Exfiltration mini-SOC »,
id `33618d7f-ca6e-490c-87cb-4c767bd11304`).

## Réponse active (défense automatisée)
Deux réponses actives Wazuh (`location: server`, pilotées en SSH depuis le
manager avec une clé dédiée générée au déploiement) :

1. **Blocage du C2 sur le firewall** — déclenché sur l'exfiltration (`100010` /
   T1041) ou la corrélation de campagne (`100030`). `block-c2-firewall.sh` se
   connecte au firewall et ajoute l'adresse du C2 (`203.0.113.50`) à l'ensemble
   nftables `blocked_c2`. Le canal d'exfiltration est **coupé**, y compris une
   connexion déjà établie (la règle de blocage précède l'acceptation des
   connexions `established`). Trace firewall : préfixe `FW_AR_BLOCK:`.

2. **Isolation réseau du poste compromis** — déclenchée sur l'exfiltration
   (`100010` / T1041) ou la corrélation (`100030`), volontairement pas sur la
   simple balise C2 (`100011`) pour que la balise puis l'exfiltration restent
   observables avant la réponse. `isolate-host-ovs.sh`
   identifie l'hôte fautif (adresse source interne de l'alerte), le mappe sur
   son port de commutateur (10.0.10.X0 → pX) et se connecte au hosts-switch pour
   poser une règle OpenFlow `drop` sur ce port (`ovs-ofctl add-flow`). Le poste
   est alors **isolé du réseau** : plus aucune communication (C2, exfiltration,
   mouvement latéral) n'est possible depuis ce poste.

Traces communes : `/var/ossec/logs/active-responses.log` (manager).

### Effet de confinement sur le poste pivoté (comportement attendu)
Le blocage du C2 au niveau du pare-feu est **volontairement global** (ensemble
nftables `blocked_c2` matché sur `ip daddr`, sans filtrage par IP source) et
couvre donc tout le segment entreprise (10.0.10.0/24), pas seulement l'hôte
fautif. Conséquence observée à la démonstration :

- host4 exfiltre → règles `100010` + `100030` → `block-c2-firewall.sh` ajoute
  `203.0.113.50` à `blocked_c2`.
- Au même instant, host1 (compromis par le pivot) vient à peine de poser sa
  persistance ; il lui reste à exécuter l'évasion (neutralisation de son agent
  Wazuh), la collecte et l'exfiltration.
- Dès le blocage posé, **l'agent Sandcat de host1 ne peut plus joindre le C2** :
  Caldera le passe en `trusted=False` après expiration de son timeout, les
  liens restants (latéral, évasion, collecte, exfil) basculent en statut `-4`
  (UNTRUSTED) et **ne s'exécutent jamais**.
- host1 reste donc compromis « dormant » : binaire Sandcat toujours en mémoire,
  `/etc/cron.d/system-update` en place, mais **sans canal de commande**.
  L'évasion n'ayant pas eu lieu, l'agent Wazuh de host1 reste actif et **le
  SOC conserve toute sa visibilité sur ce poste** (contrairement à host4 qui
  apparaît `Disconnected` dans la console).

Ce décalage de statut entre host4 (`Disconnected`) et host1 (`Active`) à la fin
d'un run est donc **le signe que la défense a contenu la propagation**, pas un
défaut du scénario. Si l'on souhaite forcer l'exécution complète de la chaîne
sur l'agent pivoté pour la pédagogie, il faut soit désactiver temporairement la
réponse active firewall, soit la restreindre à l'adresse source de l'hôte
fautif (filtrage par `ip saddr`) — au prix d'un confinement moins large.

## Bruit « légitime » (réalisme)
Chaque poste exécute périodiquement (cron, en tant que `labuser`) le script
`/usr/local/bin/noise.sh` qui simule une activité utilisateur normale, afin que
le trafic d'attaque ne soit pas le seul observé. Après un délai aléatoire de
2 à 10 s, le script choisit une action pondérée : inactivité, création d'un
fichier de travail (hors répertoires surveillés par la FIM), analyse du système
de fichiers, **connexion SSH vers un autre poste** avec échange de fichier (et
échec d'authentification occasionnel), ou **requête Internet/intranet**
(recherche, intranet, téléchargement de taille variable).

Conséquence recherchée : le mouvement latéral de l'attaque (SSH `labuser` entre
postes) se **fond** dans ce bruit — la règle `100040` (SSH interne) et l'heuristique
`100013` (HTTP sortant) remontent donc régulièrement en **basse priorité**. C'est
la **corrélation** (`100030`, balise C2 + exfiltration depuis le même hôte) et les
alertes de forte sévérité (exfiltration `100010`) qui font ressortir la campagne
réelle du bruit de fond. Le cron de bruit est posé à la construction de l'image
(référence FIM) : il ne déclenche donc aucune alerte de persistance, au contraire
de la tâche déposée au runtime par l'attaquant.

## C2 plus réaliste (bonus : HTTPS + jitter)
- **Jitter** : l'agent Sandcat balise avec un intervalle **aléatoire de 10 à 30 s**
  (`conf/agents.yml` : `sleep_min`/`sleep_max`) au lieu d'un rythme fixe, ce qui
  déjoue la détection par régularité temporelle (cadence volontairement contenue
  pour que la chaîne, jouée pas à pas par le planificateur `atomic`, reste
  rapide en démonstration).
- **HTTPS (chiffrement du canal, T1573)** : le plugin `ssl` de Caldera expose un
  frontal **HTTPS sur 8443** (haproxy, certificat auto-signé ; l'agent l'accepte
  via `InsecureSkipVerify`). On bascule l'agent en HTTPS avec :
  ```bash
  C2_SERVER=https://203.0.113.50:8443 ./scripts/attaque/apt-victim-setup.sh
  ```
  **Compromis de détection** (volontairement illustré) :
  - en **HTTP** (défaut, 8888) : les URI sont en clair → règles `1000020-1000022`
    (`/beacon`, `/file/download`, `/file/upload`) → `100010`/`100030` → **réponses
    actives** déclenchées. Détection fine et réponse automatique.
  - en **HTTPS** (8443) : les URI sont chiffrées → les règles de contenu ne
    matchent plus. Le canal reste détecté par **métadonnée TLS + destination**
    (règle Suricata `1000024` → Wazuh `100014`, T1573), mais sans la granularité
    balise/exfil : c'est tout l'enjeu réaliste du C2 chiffré (visibilité réduite).

  HTTP reste le mode par défaut pour préserver la chaîne détection→réponse complète
  de la démonstration ; HTTPS est un mode optionnel pour illustrer l'évasion par
  chiffrement.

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
   > Le planificateur **`atomic`** est employé : les capacités sont exécutées
   > **une par balise, dans l'ordre déclaré**, chaque étape attendant la fin de
   > la précédente. L'exfiltration — et donc l'isolation du poste déclenchée
   > dessus — survient ainsi réellement **en dernier**, ce qui laisse observer
   > le pivot latéral, la persistance et l'évasion avant la coupure réseau. (Le
   > planificateur `batch`, qui pousse toutes les capacités d'un coup, ferait
   > terminer l'exfiltration — un `curl` quasi instantané — avant les étapes
   > plus lentes qui la précèdent.)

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
