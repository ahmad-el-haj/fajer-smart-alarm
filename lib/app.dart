import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'features/alarm/alarm_challenge_screen.dart';
import 'features/home/home_screen.dart';
import 'services/alarm_session.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';

class FajrAlarmApp extends StatelessWidget {
  const FajrAlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'منبّه الفجر',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      builder: (context, child) {
        final textScaler = MediaQuery.textScalerOf(context);
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.4,
            ),
          ),
          child: child!,
        );
      },
      home: const AppRoot(),
    );
  }
}

class AppRoot extends StatelessWidget {
  const AppRoot({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AlarmSession>();
    final controller = context.watch<AppController>();

    // Ringing takes priority over bootstrapping so a full-screen alarm launch
    // never waits on geocoding, storage, or permission checks.
    if (session.isRinging) {
      return const AlarmChallengeScreen();
    }
    if (controller.isBootstrapping) {
      return const _BootScreen();
    }
    return const HomeScreen();
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wb_twilight_rounded, size: 54, color: AppTheme.seed),
            SizedBox(height: 16),
            Text('منبّه الفجر'),
            SizedBox(height: 18),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    );
  }
}
