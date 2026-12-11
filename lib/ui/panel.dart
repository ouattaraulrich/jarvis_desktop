import 'package:material_ui/material_ui.dart';

import '../backend/protocol.dart';
import '../state/assistant_controller.dart';
import '../state/settings.dart';
import 'theme.dart';

/// Ce que le panneau des réglages peut demander à l'application.
abstract interface class ShellActions {
  AppSettings get settings;

  /// Applique un nouveau mode / une nouvelle adresse. Renvoie un message
  /// d'erreur, ou `null` si c'est bon.
  Future<String?> applyBackend({required bool demo, required String url});
  Future<bool> isLaunchAtStartupEnabled();
  Future<void> setLaunchAtStartup(bool enabled);
  Future<void> hideOrb();
  Future<void> quit();
}

/// Carte qui s'ouvre au-dessus de l'orbe, seulement quand il le faut :
/// une demande d'autorisation de Jarvis, ou les réglages (clic droit).
class JarvisPanel extends StatelessWidget {
  const JarvisPanel({super.key, required this.controller, required this.actions});

  final AssistantController controller;
  final ShellActions actions;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final Widget content;
    if (c.confirmation case final request? when !c.settingsOpen) {
      content = _ConfirmationCard(
        request: request,
        demo: c.isDemo,
        onAnswer: c.answerConfirmation,
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsHeader(controller: c),
          Flexible(child: _SettingsView(controller: c, actions: actions)),
        ],
      );
    }
    return Container(
      width: 440,
      constraints: const BoxConstraints(maxHeight: 460),
      decoration: BoxDecoration(
        color: JarvisColors.panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: JarvisColors.panelBorder),
        boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 28, offset: Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(type: MaterialType.transparency, child: content),
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({required this.controller});
  final AssistantController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Réglages',
              style: TextStyle(
                color: JarvisColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (controller.isDemo) const _Badge(label: 'DÉMO', color: JarvisColors.warning),
          _IconBtn(
            icon: Icons.close_rounded,
            tooltip: 'Fermer (Échap)',
            onTap: controller.closeSettings,
          ),
        ],
      ),
    );
  }
}

class _ConfirmationCard extends StatelessWidget {
  const _ConfirmationCard({required this.request, required this.demo, required this.onAnswer});
  final ConfirmationRequest request;
  final bool demo;
  final void Function(bool approved) onAnswer;

  @override
  Widget build(BuildContext context) {
    final color = JarvisColors.risk(request.risk);
    final riskLabel = switch (request.risk) {
      RiskLevel.low => 'Risque faible',
      RiskLevel.medium => 'Risque moyen',
      RiskLevel.high => 'Risque élevé',
      RiskLevel.critical => 'Risque critique',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  request.title,
                  style: const TextStyle(
                    color: JarvisColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (demo) const _Badge(label: 'DÉMO', color: JarvisColors.warning),
              _Badge(label: riskLabel.toUpperCase(), color: color),
            ],
          ),
          if (request.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              request.message,
              style: const TextStyle(color: JarvisColors.textDim, fontSize: 13, height: 1.35),
            ),
          ],
          if (request.details case final details?) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0x33000000),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                details,
                style: const TextStyle(
                  color: JarvisColors.text,
                  fontSize: 12,
                  fontFamily: 'Consolas',
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                autofocus: true, // Entrée = refuser, par sécurité
                onPressed: () => onAnswer(false),
                child: const Text('Refuser'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => onAnswer(true),
                child: const Text('Autoriser'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Réglages
// ---------------------------------------------------------------------------

class _SettingsView extends StatefulWidget {
  const _SettingsView({required this.controller, required this.actions});
  final AssistantController controller;
  final ShellActions actions;

  @override
  State<_SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<_SettingsView> {
  late final TextEditingController _url;
  late bool _demo;
  bool? _startup;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.actions.settings.backendUrl);
    _demo = widget.actions.settings.demoMode;
    widget.actions.isLaunchAtStartupEnabled().then((v) {
      if (mounted) setState(() => _startup = v);
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.actions.applyBackend(demo: _demo, url: _url.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = widget.actions.settings;
    final dirty = _demo != s.demoMode || _url.text.trim() != s.backendUrl;
    const label = TextStyle(color: JarvisColors.text, fontSize: 13, fontWeight: FontWeight.w600);
    const hint = TextStyle(color: JarvisColors.textDim, fontSize: 12, height: 1.35);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SwitchRow(
            title: 'Mode démo',
            subtitle: 'Scénario d’exemple, sans backend. Rien n’est exécuté.',
            value: _demo,
            onChanged: (v) => setState(() => _demo = v),
          ),
          const SizedBox(height: 10),
          const Text('Adresse du backend (WebSocket)', style: label),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: JarvisColors.field,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _url,
              enabled: !_demo,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                color: _demo ? JarvisColors.textFaint : JarvisColors.text,
                fontSize: 13,
                fontFamily: 'Consolas',
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 11),
                hintText: AppSettings.defaultBackendUrl,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            c.connected
                ? 'Connecté : ${c.backend.description}'
                    '${c.backendName == null ? '' : ' (${c.backendName})'}'
                : 'Non connecté : ${c.backend.description}'
                    '${c.connectionProblem == null ? '' : '\n${c.connectionProblem}'}',
            style: hint.copyWith(color: c.connected ? JarvisColors.success : JarvisColors.textDim),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 6),
            Text(error, style: hint.copyWith(color: JarvisColors.danger)),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: dirty && !_saving ? _apply : null,
              child: Text(_saving ? 'Application…' : 'Appliquer'),
            ),
          ),
          const Divider(color: JarvisColors.panelBorder, height: 24),
          _SwitchRow(
            title: 'Lancer au démarrage de Windows',
            subtitle: 'L’orbe apparaît dès l’ouverture de session.',
            value: _startup ?? false,
            onChanged: _startup == null
                ? null
                : (v) async {
                    await widget.actions.setLaunchAtStartup(v);
                    final now = await widget.actions.isLaunchAtStartupEnabled();
                    if (mounted) setState(() => _startup = now);
                  },
          ),
          const Divider(color: JarvisColors.panelBorder, height: 24),
          const Text('Raccourcis', style: label),
          const SizedBox(height: 6),
          const _Shortcut(keys: 'Ctrl + Alt + J', action: 'Parler / finir de parler'),
          const _Shortcut(keys: 'Ctrl + Alt + K', action: 'Interrompre Jarvis'),
          const _Shortcut(keys: 'Échap', action: 'Refuser une demande / fermer'),
          const _Shortcut(keys: 'Clic droit sur l’orbe', action: 'Ouvrir les réglages'),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: widget.actions.hideOrb,
                child: const Text('Masquer l’orbe'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: JarvisColors.danger),
                onPressed: widget.actions.quit,
                child: const Text('Quitter'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Orbe masqué : Ctrl+Alt+J le fait réapparaître.',
            style: hint,
            textAlign: TextAlign.right,
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: JarvisColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: JarvisColors.textDim, fontSize: 12),
              ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.keys, required this.action});
  final String keys;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              keys,
              style: const TextStyle(
                color: JarvisColors.cyan,
                fontSize: 12,
                fontFamily: 'Consolas',
              ),
            ),
          ),
          Expanded(
            child: Text(action, style: const TextStyle(color: JarvisColors.textDim, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Petits éléments
// ---------------------------------------------------------------------------

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: Container(
          width: 32,
          height: 32,
          margin: const EdgeInsets.all(2),
          child: Icon(icon, size: 18, color: JarvisColors.textDim),
        ),
      ),
    );
  }
}
