# Consommation du fond animé

Mesures du 30 décembre 2026. Le même fond est affiché figé, puis animé : l'écart est le coût de l'animation.

| Fond | Figé | Animé | Écart moyen | Écarts des 3 passages |
|---|---|---|---|---|
| 720p, 30 i/s, 5 Mbit/s | 2,27 W | 2,32 W | +0,05 W | -0,05 à +0,12 |
| 1080p, 30 i/s, 3,5 Mbit/s | 2,17 W | 2,20 W | +0,03 W | -0,15 à +0,13 |
| 1080p, 30 i/s, 10 Mbit/s | 2,14 W | 2,20 W | +0,05 W | -0,01 à +0,08 |
| 1080p, 30 i/s, 41 Mbit/s | 2,14 W | 2,29 W | +0,15 W | +0,04 à +0,30 |
| 1080p, 60 i/s, 17 Mbit/s | 2,07 W | 2,31 W | +0,24 W | +0,19 à +0,34 |
| 4K, 30 i/s, HEVC, 53 Mbit/s | 2,18 W | 2,43 W | +0,25 W | +0,10 à +0,40 |
| 4K, 60 i/s, HEVC, 121 Mbit/s | 2,20 W | 2,47 W | +0,26 W | +0,15 à +0,33 |
| GIF 1080p, 25 i/s, lu tel quel (ancienne version) | 2,33 W | 4,46 W | **+2,12 W** | +2,05 à +2,25 |
| Le même GIF, converti en vidéo à l'import | 2,27 W | 2,20 W | -0,06 W (nul, au bruit près) | -0,15 à +0,04 |

## Lecture

- Les mesures d'un même fond figé varient déjà de ±0,15 W environ : un écart de moins de 0,1 W n'est pas significatif.
- Passer de 30 à 60 images par seconde ou de 1080p à 4K coûte environ 0,2 W de plus. L'effet du débit seul est plus incertain.
- Ancienne et nouvelle versions ne se distinguent pas sur les vidéos (1080p : +0,02 W avant ; 4K 60 i/s : +0,06 W avant). Le seul gain démontré ici est celui du GIF.

## Autonomie (estimations, pas des mesures)

Calculées pour une batterie d'environ 52 Wh et un Mac qui consomme 6 W en usage courant :

| Fond | Autonomie |
|---|---|
| Figé | 8 h 40 |
| Vidéo 1080p à 30 i/s | environ 5 minutes de moins |
| Vidéo 1080p à 60 i/s ou 4K | environ 20 minutes de moins |
| Grand GIF non converti | environ 2 h 15 de moins |

## Conditions

- MacBook Air M5, macOS 26.6.2, sur batterie, mode économie d'énergie désactivé, Mac au repos.
- Fond affiché sur tout l'écran intégré. Aucun écran externe détecté juste après la mesure ; ce point n'a pas été relevé pendant.
- Puissance du Mac entier, lue dans le contrôleur système (clé SMC `PSTR`), moyennée sur 10 secondes, 3 passages.
- Vidéos de synthèse (dégradés animés et grain), sans piste audio.

Non mesuré : deux écrans, le gain de la coupure audio en sourdine, d'autres modèles de Mac.

Les relevés bruts sont dans [benchmark-2026-12-30.txt](benchmark-2026-12-30.txt) (`new` : cette version, `old` : la précédente).

## Refaire la mesure

Le fond couvre tous les écrans ; tout mouvement de la souris arrête la mesure.

```bash
swift run -c release EnergyBenchmark 10 3 video1.mp4 video2.mp4
```
