# AnimatedBG-macOS

App de barre des menus pour macOS 14 et plus, qui joue une vidéo ou un GIF en fond d'écran, derrière les icônes du bureau.

## Construire et lancer

Les outils en ligne de commande d'Apple suffisent (`xcode-select --install`), Xcode n'est pas nécessaire.

```bash
scripts/build-app.sh
open build/AnimatedBG.app
```

L'app apparaît dans la barre des menus, pas dans le Dock. Pour utiliser le lancement à l'ouverture de session, copie d'abord `AnimatedBG.app` dans `/Applications`.

## Tests

```bash
scripts/test.sh
```

## Synchronisation avec Safari

À chaque changement de fond, l'app enregistre le fond de l'écran principal dans `~/Documents/backgrounds` :

- `fond-actuel.jpg` : une image fixe ;
- `Fond AnimatedBG.user.js` : cette image et une petite version animée, lisibles par l'extension Userscripts dans Safari.

[Safari translucide](https://github.com/Yloan/extention-transparency-browser) l'affiche ensuite derrière les sites. macOS demande une fois l'accès au dossier Documents.

Le bureau et Safari montrent le même moment de la boucle : chacun se cale sur l'heure du Mac (`WallpaperClock`). Après une pause, l'animation reprend donc là où l'heure la place, pas là où elle s'était arrêtée.

## Consommation

Une vidéo 1080p à 30 images par seconde ajoute environ 0,05 W à un MacBook Air M5, une vidéo 4K environ 0,25 W. Un grand GIF en ajoutait plus de 2 W : il est maintenant converti en vidéo à l'import. Détails et méthode : [docs/BENCHMARK.md](docs/BENCHMARK.md).

L'animation s'arrête quand des fenêtres opaques cachent tout le fond, et continue dès qu'une partie reste visible.

## Organisation du code

| Dossier | Rôle |
|---|---|
| `Sources/AnimatedBGCore` | Modèles, interfaces entre modules, état de l'app (`AppModel`) |
| `Sources/WallpaperEngine` | Fenêtres derrière les icônes, lecture des vidéos et des GIF |
| `Sources/WallpaperLibrary` | Import, miniatures, sauvegarde des réglages |
| `Sources/PlaybackPolicy` | Pause sur batterie, en veille ou écran verrouillé |
| `Sources/AppUI` | Menu, fenêtre bibliothèque, réglages |
| `Sources/EnergyBenchmark` | Outil de mesure de la consommation, hors de l'app |
| `Sources/AnimatedBG` | Point d'entrée, assemble les modules |

Les données de l'app sont dans `~/Library/Application Support/AnimatedBG`.
