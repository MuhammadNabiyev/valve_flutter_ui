import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vc_ui/vc_ui.dart';
import 'core/api.dart';
import 'core/hub.dart';
import 'core/session.dart';
import 'pages/connect_page.dart';
import 'pages/login_page.dart';
import 'shell/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session(Api(), await SharedPreferences.getInstance());
  await vcOpenWindow(title: 'ValveControl');
  runApp(ValveControlApp(session: session));
  await session.restore();
}

class ValveControlApp extends StatelessWidget {
  const ValveControlApp({super.key, required this.session, this.home});
  final Session session;

  /// Testlər bir səhifəni ayrıca aça bilsin deyə.
  final Widget? home;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          title: 'ValveControl',
          debugShowCheckedModeBanner: false,
          theme: vcTheme(),
          themeAnimationDuration: Duration.zero,
          locale: const Locale('az'),
          supportedLocales: const [Locale('az')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => VcToasts.host(child: child!),
          home: home ?? const _Gate(),
        ),
      );
}

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    return switch (s.stage) {
      SessionStage.loading => const Scaffold(body: Column(children: [VcTitleBar(name: 'ValveControl'), Expanded(child: SizedBox())])),
      SessionStage.noServer => const ConnectPage(),
      SessionStage.signedOut => const LoginPage(),
      SessionStage.mustChangePassword => const NewPasswordPage(),
      SessionStage.ready => ChangeNotifierProvider(
          key: ValueKey('${s.server}/${s.user!.id}'),
          create: (_) => Hub(s)..start(),
          child: const Shell(),
        ),
    };
  }
}
