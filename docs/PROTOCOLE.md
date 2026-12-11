# Protocole interface ↔ backend de Jarvis

Ce document s'adresse à la personne qui écrit le **backend** : reconnaissance vocale, IA, actions sur Windows. L'interface Flutter (ce projet) affiche seulement l'orbe, plus une carte quand une autorisation est demandée (et les réglages au clic droit). Elle **n'écoute pas le micro et ne parle pas** : le backend s'occupe du son et de la voix et lui envoie ce qu'il faut afficher.

## Transport

- **WebSocket**. Par défaut, l'interface se connecte à `ws://127.0.0.1:8765`. L'adresse se règle dans les réglages (clic droit sur l'orbe → Réglages) ou avec l'argument `--backend=ws://hote:port/chemin`.
- Chaque message est **un objet JSON envoyé dans une trame texte**, avec un champ `"type"`.
- Si le backend n'est pas joignable, l'interface réessaie toute seule : après 1 s, 2 s, 4 s, 8 s, puis toutes les 10 s. Vous pouvez donc démarrer le backend avant ou après l'interface.
- Une seule interface se connecte à la fois : l'application empêche le lancement de deux orbes.
- Les **types inconnus et les messages invalides sont ignorés** sans planter. Le backend peut donc ajouter de nouveaux types sans casser l'interface.

## Déroulé typique (requête vocale)

```
Interface                         Backend
   | -- hello ----------------------> |
   | <------------------------ hello  |   (facultatif)
   |                                  |
   | (clic sur l'orbe)                |
   | -- start_listening ------------> |   le backend ouvre le micro
   | <-- status: listening ---------- |
   | <-- audio_level (×20/s) -------- |   anime l'orbe
   | <-- transcript (final:false) --- |   texte partiel
   | <-- transcript (final:true) ---- |   demande finale de l'utilisateur
   | <-- status: thinking ----------- |
   | <-- status: executing ---------- |
   | <-- activity (running → done) -- |   étapes de la tâche
   | <-- status: speaking ----------- |
   | <-- response_delta ×N ---------- |   texte de la réponse, au fil de l'eau
   | <-- audio_level (source:tts) --- |   l'orbe suit la voix de Jarvis
   | <-- response_done -------------- |
   | <-- status: idle --------------- |   l'orbe revient au repos
```

Le mot d'activation (« Hey Jarvis ») est géré par le backend. Quand il l'entend, il envoie simplement `status: listening` sans attendre de `start_listening` : l'orbe s'anime de la même façon.

## Messages du backend vers l'interface

Pour l'instant, l'interface **n'affiche que l'orbe** (et les cartes d'autorisation). Le texte (`transcript`, `response_*`), les étapes (`activity`) et les erreurs sont bien reçus et gardés en mémoire (`AssistantController.messages`, `activities`, `lastError`), mais pas affichés. Envoyez-les quand même : une vue texte pourra être ajoutée sans changer le backend.

| type | champs | effet |
|---|---|---|
| `hello` | `name`?, `version`? | Nom affiché dans les réglages. |
| `status` | `state` : `idle` \| `listening` \| `thinking` \| `executing` \| `speaking` \| `error` ; `detail`? (texte court) | Change l'animation et la couleur de l'orbe. `detail` : texte court (ex. « Ouverture de VS Code… »), gardé en mémoire. Avec `error`, l'orbe devient rouge. |
| `audio_level` | `level` : 0.0 à 1.0 ; `source` : `mic` \| `tts` | Fait réagir l'orbe au son. À envoyer environ 15 à 30 fois par seconde pendant l'écoute et la parole. Envoyez 0 à la fin. |
| `transcript` | `text`, `final` : bool | Avec `final: false`, texte partiel. Avec `final: true`, devient la demande de l'utilisateur et vide les étapes de la requête précédente. |
| `response_delta` | `id`, `text` | **Ajoute** `text` à la réponse `id`. |
| `response_done` | `id`, `text`? | Termine la réponse. Si `text` est fourni, il **remplace** tout le texte reçu. |
| `activity` | `id`, `label`, `state` : `running` \| `done` \| `failed` | Une étape de la tâche. Renvoyez le même `id` pour la mettre à jour. |
| `confirmation_request` | `id`, `title`, `message`?, `risk` : `low` \| `medium` \| `high` \| `critical`, `details`?, `timeout_s`? | Affiche une carte avec **Refuser / Autoriser**. Échap = Refuser, et Refuser a le focus par défaut. L'orbe devient orange. |
| `confirmation_cancelled` | `id` | Retire la carte (délai expiré, ou validation reçue par la voix). |
| `error` | `message` | Message d'erreur (gardé en mémoire). |

## Messages de l'interface vers le backend

| type | champs | quand |
|---|---|---|
| `hello` | `client` : `"jarvis_desktop"`, `version`, `protocol` : `1` | À chaque connexion. |
| `start_listening` | | Clic sur l'orbe (ou Ctrl+Alt+J) au repos. |
| `stop_listening` | | Nouveau clic pendant l'écoute : l'utilisateur a fini de parler. |
| `text_input` | `text` | Message tapé au clavier. Pas envoyé pour l'instant (l'interface n'a pas de zone de saisie), mais prévu par le protocole. **Ne renvoyez pas** de `transcript` pour ce texte. |
| `interrupt` | | Clic sur l'orbe pendant `thinking` / `executing` / `speaking`, ou Ctrl+Alt+K. Arrêtez la voix et la tâche en cours, puis renvoyez `status: idle`. |
| `confirmation_response` | `id`, `approved` : bool | Réponse à une `confirmation_request`. |

## Exemples

```json
{"type": "status", "state": "executing", "detail": "Ouverture de VS Code…"}
{"type": "activity", "id": "t1", "label": "Ouverture de VS Code", "state": "running"}
{"type": "activity", "id": "t1", "label": "Ouverture de VS Code", "state": "done"}
{"type": "response_delta", "id": "r42", "text": "C'est ouvert, "}
{"type": "response_delta", "id": "r42", "text": "le projet se lance."}
{"type": "response_done", "id": "r42"}
{"type": "confirmation_request", "id": "c7", "title": "Mettre 3 fichiers à la corbeille ?",
 "message": "Dossier Téléchargements, fichiers .tmp", "risk": "high",
 "details": "C:\\Users\\X\\Downloads\\a.tmp\n…", "timeout_s": 60}
```

## Squelette de backend en Python (à compléter)

```python
# pip install websockets
import asyncio, json, websockets

async def handler(ws):
    async def send(**msg): await ws.send(json.dumps(msg))
    async for raw in ws:
        msg = json.loads(raw)
        if msg["type"] == "text_input":
            await send(type="status", state="thinking")
            # ... appeler l'IA ici ...
            await send(type="status", state="speaking")
            await send(type="response_delta", id="r1", text="Réponse à : " + msg["text"])
            await send(type="response_done", id="r1")
            await send(type="status", state="idle")
        elif msg["type"] == "interrupt":
            await send(type="status", state="idle")

async def main():
    async with websockets.serve(handler, "127.0.0.1", 8765):
        await asyncio.Future()

asyncio.run(main())
```

Pour tester l'interface avec ce backend : lancez le script, puis dans Jarvis ouvrez Réglages, désactivez « Mode démo » et cliquez « Appliquer ».

## Autre transport

Si vous préférez autre chose que WebSocket (gRPC, HTTP + SSE, une DLL...), il suffit d'écrire une classe qui implémente `JarvisBackend` (`lib/backend/jarvis_backend.dart`) et de la renvoyer depuis `AppSettings.createBackend` (`lib/state/settings.dart`). Le reste de l'interface ne change pas.
