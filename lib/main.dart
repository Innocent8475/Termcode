import 'package:flutter/services.dart';
// Flutter's OWN material localizations (distinct from material_ui's fork
// re-export): the vendored xterm imports Flutter material, whose
// SelectionArea — the OS-native selection layer of the terminal — looks
// up Flutter's MaterialLocalizations.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fl;
import 'package:material_ui/material_ui.dart';

import 'config/app_paths.dart';
import 'config/native_env.dart';
import 'screens/onboarding_screen.dart';
import 'screens/workspace_screen.dart';
import 'state/app_state.dart';
import 'terminal/ubuntu_service.dart';
import 'theme/app_text.dart';
import 'theme/app_theme.dart';

/// The app's navigator: openConfigInEditor pops back to the workspace
/// root with it — the config editor opens in front, never behind settings.
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // design.md §7.1: edge to edge, the page draws under the status bar.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await AppPaths.init();
  await NativeEnv.init();
  UbuntuService.instance.init(
    nativeLibraryDir: NativeEnv.nativeLibraryDir,
    deviceAbi: NativeEnv.ubuntuAbi,
  );
  final state = await AppState.create();
  AppText.configure(
    ui: state.config.uiFont,
    monoFont: state.settings.s('editorFont'),
  );
  AppText.setScale(state.settings.d('textScale'));
  runApp(TermCodeApp(state: state));
  state.restoreSession();
}

class TermCodeApp extends StatefulWidget {
  const TermCodeApp({super.key, required this.state});
  final AppState state;

  @override
  State<TermCodeApp> createState() => _TermCodeAppState();
}

class _TermCodeAppState extends State<TermCodeApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: Builder(
        builder: (context) {
          final s = AppScope.of(context);
          AppText.configure(
            ui: s.config.uiFont,
            monoFont: s.settings.s('editorFont'),
          );
          AppText.setScale(s.settings.d('textScale'));
          final platform =
              WidgetsBinding.instance.platformDispatcher.platformBrightness;
          final def = s.themeFor(platform);
          final dark = def.brightness == Brightness.dark;
          return MaterialApp(
            title: 'TermCode',
            // Delegates for both the material_ui fork AND Flutter's own
            // material library: the vendored xterm imports Flutter material,
            // whose SelectionArea (the OS-native selection layer of the
            // terminal) looks up Flutter's MaterialLocalizations.
            localizationsDelegates: const [
              fl.DefaultMaterialLocalizations.delegate,
            ],
            debugShowCheckedModeBanner: false,
            theme: AppTheme.build(def, s.config),
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                statusBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarIconBrightness: dark
                    ? Brightness.light
                    : Brightness.dark,
                systemNavigationBarContrastEnforced: false,
              ),
              child: child!,
            ),
            navigatorKey: navigatorKey,
            home: s.onboarded
                ? const WorkspaceScreen()
                : const OnboardingScreen(),
          );
        },
      ),
    );
  }
}
