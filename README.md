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

## Organisation du code

| Dossier | Rôle |
|---|---|
| `Sources/AnimatedBGCore` | Modèles, interfaces entre modules, état de l'app (`AppModel`) |
| `Sources/WallpaperEngine` | Fenêtres derrière les icônes, lecture des vidéos et des GIF |
| `Sources/WallpaperLibrary` | Import, miniatures, sauvegarde des réglages |
| `Sources/PlaybackPolicy` | Pause sur batterie, en veille, écran verrouillé ou bureau masqué |
| `Sources/AppUI` | Menu, fenêtre bibliothèque, réglages |
| `Sources/AnimatedBG` | Point d'entrée, assemble les modules |

Les données de l'app sont dans `~/Library/Application Support/AnimatedBG`.
