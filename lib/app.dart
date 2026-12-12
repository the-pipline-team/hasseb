// TODO(P3; Design system and navigation; implement the application root and onboarding redirect guard):
// TODO(P3 dependencies: P1 startup/settings providers and P3 router):
import 'package:material_ui/material_ui.dart';

class HassebApp extends StatelessWidget {
  const HassebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hasseb',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4A90A4)),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(child: Text('Hasseb - repository scaffold')),
      ),
    );
  }
}
