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

## Écran de verrouillage

Sous macOS 26, le menu « Écran de verrouillage » ajoute une vidéo de la bibliothèque aux fonds animés de macOS. La première fois, il faut la choisir dans Réglages Système > Fond d'écran, section « AnimatedBG ». Les vidéos suivantes prennent sa place sans autre réglage.

macOS n'offre pas de moyen officiel de le faire : l'app modifie la liste des fonds animés dans `~/Library/Application Support/com.apple.wallpaper`, après en avoir gardé une copie dans `LockScreenBackup`. « Retirer de l'écran de verrouillage » annule ces changements.

## Consommation

Une vidéo 1080p à 30 images par seconde ajoute environ 0,05 W à un MacBook Air M5, une vidéo 4K environ 0,25 W. Un grand GIF en ajoutait plus de 2 W : il est maintenant converti en vidéo à l'import. Détails et méthode : [docs/BENCHMARK.md](docs/BENCHMARK.md).

Une vidéo plus grande que l'écran du Mac, par exemple en 4K, est lue dans une copie réduite à la taille de cet écran. L'original reste dans la bibliothèque.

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
