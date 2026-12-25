# Proposition : charger `scan.rules` au déploiement

**Statut : à revoir avec l'équipe, non appliqué.** Aujourd'hui, `lab.clab.yml` ne charge que `configs/suricata/local.rules`.

## Modification proposée
Dans la section `suricata` de `lab.clab.yml`, sans toucher à `local.rules` :

```yaml
binds:
  - configs/suricata:/etc/suricata/custom-rules:ro
  - configs/attaque:/etc/suricata/attaque-rules:ro   # ligne ajoutée
exec:
  # remplace la commande suricata actuelle ; les autres lignes exec ne changent pas
  - suricata -c /etc/suricata/suricata.yaml -S /etc/suricata/*-rules/*.rules -i eth1 -D
```

## Vérifié
- `suricata -T` accepte ce motif et charge les 2 fichiers et les 2 règles.

## À vérifier ou à décider
- Containerlab doit transmettre le motif `*` tel quel à Suricata.
- `lab.clab.yml` contient des marqueurs de conflit sur `develop` : ils sont à résoudre par l'équipe avant de reporter ces lignes.
- Sur `develop`, `hosts-switch.flows` ne copie plus le trafic vers Suricata (aucune action `output:8`) : sans copie, `scan.rules` ne verrait pas le trafic entre hôtes.
