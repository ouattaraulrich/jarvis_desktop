import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'state/settings.dart';
import 'window/overlay_window.dart';

/// Port local réservé pour empêcher deux orbes de tourner en même temps
/// (ex. lancement automatique + double-clic sur l'exe).
const _singleInstancePort = 47653;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final ServerSocket lock;
  try {
    lock = await ServerSocket.bind(InternetAddress.loopbackIPv4, _singleInstancePort);
  } on SocketException {
    debugPrint('[jarvis] déjà lancé : cette instance s’arrête.');
    exit(0);
  }

  debugOpaqueBackground = args.contains('--opaque');
  await windowManager.ensureInitialized();
  final settings = await AppSettings.load(args);
  final overlay = OverlayWindow();

  const options = WindowOptions(
    title: 'Jarvis',
    size: OverlayWindow.size,
    backgroundColor: Colors.transparent,
    skipTaskbar: true,
    titleBarStyle: TitleBarStyle.hidden,
    alwaysOnTop: true,
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    await overlay.setup();
    await windowManager.show();
  });

  runApp(JarvisApp(settings: settings, overlay: overlay));
  // Garde le verrou ouvert pendant toute la vie de l'application.
  lock.listen((client) => client.destroy());
}
