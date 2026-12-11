# Jarvis — interface desktop (Flutter, Windows)

Un **orbe animé posé en bas au centre de l'écran**, au-dessus de la barre des tâches, dans l'esprit de Siri. Il réagit à la voix, montre quand Jarvis écoute, réfléchit, exécute ou parle, Rien d'autre n'est affiché : pas de fenêtre ni de fond derrière. Une carte n'apparaît au-dessus que lorsque Jarvis demande une autorisation (« Refuser / Autoriser »), ou quand on ouvre les réglages par un clic droit.

Ce projet ne contient **que l'interface**. Le backend (micro, reconnaissance vocale, IA, actions sur Windows) se branche par WebSocket. Le contrat est décrit dans **[docs/PROTOCOLE.md](docs/PROTOCOLE.md)**.

## Utilisation

| Action | Effet |
|---|---|
| Clic sur l'orbe / **Ctrl+Alt+J** | Parler. Un deuxième clic : « j'ai fini de parler ». Pendant que Jarvis réfléchit ou parle : l'interrompre. |
| **Ctrl+Alt+K** | Interrompre Jarvis. |
| Clic droit sur l'orbe | Réglages : mode démo, adresse du backend, lancement au démarrage, masquer, quitter. |
| **Échap** | Refuser la demande d'autorisation affichée, ou fermer les réglages. |

Partout ailleurs, la fenêtre laisse passer les clics : l'orbe ne gêne jamais les applications en dessous.

### Couleurs de l'orbe

Une sphère de verre violette, avec des rubans de lumière qui tournent autour d'un cœur blanc, comme l'orbe de Siri. Leurs couleurs changent selon l'état :

| État | Apparence |
|---|---|
| Repos | petite, rubans magenta / cyan / bleu / vert, respire doucement |
| Écoute | grossit, ondes autour, suit le niveau du micro |
| Réflexion | tourbillon bleu-violet, arc qui tourne |
| Exécution | tourbillon turquoise, arc qui tourne |
| Parole | rose / magenta, pulse avec la voix |
| Confirmation | orange |
| Erreur | rouge |
| Backend déconnecté | gris, presque immobile |

### Mode démo

Tant qu'aucun backend n'existe, l'appli démarre en **mode démo** : un scénario scripté qui envoie les mêmes événements qu'un vrai backend, pour voir l'interface fonctionner. Il **n'écoute pas le micro et n'exécute rien**. Au survol de l'orbe, « Mode démo » est indiqué, et un badge **DÉMO** apparaît sur les cartes de confirmation et dans les réglages. Pour le désactiver : clic droit sur l'orbe → Réglages → « Mode démo » → Appliquer.

## Lancer en développement

Prérequis : Flutter (testé avec 3.50.1) et Visual Studio 2022 avec la charge « Développement Desktop en C++ ».

```powershell
cd C:\Users\DELL\jarvis_desktop
flutter pub get
flutter run -d windows
```

Arguments utiles : `--demo`, `--backend=ws://127.0.0.1:8765`, et `--opaque` (diagnostic : fond gris au lieu de transparent, pour faire des captures). Exemple : `flutter run -d windows -a --demo`.

## Compiler l'application

```powershell
cd C:\Users\DELL\jarvis_desktop
flutter build windows --release
```

Le résultat est dans `build\windows\x64\runner\Release\`. Il faut **tout le dossier** (`jarvis_desktop.exe` + les DLL + `data\`) : copiez-le où vous voulez et lancez `jarvis_desktop.exe`.

## Tests

```powershell
flutter analyze
flutter test
```

## Organisation du code

```
lib/
  main.dart                     démarrage, fenêtre transparente, une seule instance
  app.dart                      écran principal : orbe + carte, clics traversants, raccourcis
  backend/
    protocol.dart               événements et commandes (le contrat, en Dart)
    jarvis_backend.dart         interface à implémenter pour brancher un backend
    websocket_backend.dart      backend réel par WebSocket (reconnexion automatique)
    demo_backend.dart           scénario de démonstration
  state/
    assistant_controller.dart   état de l'interface construit à partir des événements
    settings.dart               réglages enregistrés (mode démo, adresse)
  ui/
    orb.dart                    l'orbe animé (CustomPainter)
    panel.dart                  carte au-dessus de l'orbe : demande d'autorisation ou réglages
    theme.dart                  couleurs
  window/
    overlay_window.dart         placement en bas au centre + clics traversants
docs/PROTOCOLE.md               protocole pour la personne qui fait le backend
test/                           tests (protocole, état, WebSocket réel, démo, widgets)
```

## Limites connues

- L'orbe s'affiche sur l'écran **principal** uniquement.
- Il reste visible au-dessus des applications en plein écran (jeux, vidéos). Masquez-le depuis les réglages si besoin, puis Ctrl+Alt+J pour le faire revenir.
- Si un autre logiciel utilise déjà Ctrl+Alt+J, K ou T, ce raccourci ne fonctionnera pas (le clic sur l'orbe, lui, marche toujours).
