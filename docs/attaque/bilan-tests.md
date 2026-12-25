# Bilan des tests d'attaque : 25 décembre 2026

**Conclusion :** un scan de ports lancé depuis `host4` est détecté par Suricata et remonté dans Wazuh. Cinq connexions espacées ne déclenchent aucune alerte de scan. Depuis la `rev:2` de `scan.rules`, un scan court produit une seule alerte au lieu de 15.

## Conditions
- Labo Containerlab sous WSL 2 (Ubuntu), branche `attaque`, commit 5270237.
- Source : `host4` (10.0.10.40). Cible unique : `host1` (10.0.10.10), par `eth1`.
- Règles : `configs/suricata/local.rules` (sid 1000001) et `configs/attaque/scan.rules` en version `rev:1` (sid 1000010, une alerte par SYN au-delà de 15 en 10 s par source). La `rev:2` actuelle (`threshold:type both`) regroupe ces alertes ; ses résultats sont dans une section dédiée.

## Résultats avec la `rev:1` (heures UTC)
| Test | Heure | Alertes Suricata | Alertes Wazuh |
|---|---|---|---|
| 3 pings | 11:51:11 | 2 (sid 1000001) | 2 |
| Scan de 30 ports TCP en 6 s | 12:05:40 | 15 (sid 1000010) | 15 |
| 5 connexions TCP, une toutes les 3 s | 12:13:31 | 0 (sid 1000010) | 0 |

Dans Wazuh, les alertes portent la règle 86601 (niveau 3) et viennent de l'agent 005 `suricata`.

## Preuves avec la `rev:1`
| Événement | `flow_id` | Suricata | Wazuh |
|---|---|---|---|
| Ping (aller) | 2137088982760919 | 11:51:11.956 | 11:51:11.969 |
| Scan, première alerte (port 465) | 2140763458037267 | 12:05:43.695 | 12:05:44.143 |
| Scan, dernière alerte (port 9200) | 607590166405502 | 12:05:46.665 | 12:05:48.144 |

Les 15 `flow_id` du scan se retrouvent dans Wazuh. Les 5 connexions espacées figurent dans `eve.json` comme flux sans alerte.

## Résultats avec la `rev:2` (heures UTC)
Règles `local.rules` + `scan.rules` chargées temporairement, Suricata avec 16 threads de capture, aucun paquet perdu.

| Test | Heure | Connexions vues | Alertes Suricata (sid 1000010) | Alertes Wazuh (règle 86601) |
|---|---|---|---|---|
| Scan 1, 30 ports | 12:20:19 à 12:20:25 | 30 sur 30 | 1 | 1 |
| Scan 2, 17 s après | 12:20:42 à 12:20:49 | 30 sur 30 | 1 | 1 |
| 5 connexions, une toutes les 3 s | 12:21:01 à 12:21:13 | 5 sur 5 | 0 | 0 |
| **Total** | | **65 sur 65** | **2** | **2** |

Les deux alertes partent sur le port 445, le 15e testé, conformément au seuil :

| Scan | `flow_id` | Suricata | Wazuh | ID Wazuh |
|---|---|---|---|---|
| 1 | 1727274375983651 | 12:20:22.271 | 12:20:22.327 | 1798201222.4962365 |
| 2 | 1461486764280462 | 12:20:45.799 | 12:20:46.335 | 1798201246.4963845 |

Connexions espacées, vues par Suricata sans alerte :

| Port | `flow_id` |
|---|---|
| 22 | 1471843892243290 |
| 80 | 102401273986547 |
| 443 | 991211813715849 |
| 8080 | 1880748006938024 |
| 3306 | 508815928364156 |

## Coupures de Suricata
- Chargement de `scan.rules` : environ 40 s (12:04:33 à 12:05:12), à cause d'une erreur du script de redémarrage.
- Restauration après les tests de la `rev:1` : environ 3 s (12:13:49 à 12:13:52).
- Chargement de la `rev:2` : environ 3 s (12:20:07 à 12:20:10).

## Limites
- `scan.rules` n'est pas chargée par défaut : après un déploiement normal, un scan n'est pas détecté. Voir [la proposition d'intégration](integration-scan-rules.md).
- Tous les ports testés étaient fermés sur `host1` : aucun échange applicatif complet n'a été testé.
- `rev:2` : ni un scan de plus de 10 s, ni un trafic lent prolongé n'ont été testés en conditions réelles. Hors ligne, la lecture de captures sur plusieurs threads a donné des comptages différents dans ces deux cas (2 alertes au lieu de 3 sur 150 ports en 30 s, 1 au lieu de 0 sur 30 SYN en 60 s). En mono-thread, les comptages étaient ceux attendus.
- Un scan lent, sous 15 SYN en 10 s, n'est pas détecté.
- Le trafic du VLAN PC vers le SOC n'est pas copié vers Suricata (`configs/switch.flows`, priorité 100) : un scan du SOC ne serait pas vu.

## Rejouer le scan
Depuis la racine du dépôt, dans Ubuntu :

```bash
docker exec -i secres-soc-host4 bash -s -- scan < scripts/attaque/simulate.sh
```

Le script refuse toute autre machine que `host4` et n'accepte aucune cible en argument.
