import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'home_page.dart';
import 'settings_page.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0xFF0D1016),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final state = await AppState.load();
  runApp(EpicFreeApp(state: state));
}

class EpicFreeApp extends StatelessWidget {
  final AppState state;
  const EpicFreeApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: kAccent, brightness: Brightness.dark);
    return MaterialApp(
      title: 'Epic 喜加一',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: kBg,
        splashFactory: InkRipple.splashFactory,
      ),
      home: RootShell(state: state),
    );
  }
}

class RootShell extends StatefulWidget {
  final AppState state;
  const RootShell({super.key, required this.state});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: IndexedStack(
        index: _index,
        children: [
          HomePage(state: widget.state),
          SettingsPage(state: widget.state),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xF20D1016),
          border: Border(top: BorderSide(color: kLine)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                _tab(0, '🎁', '游戏'),
                _tab(1, '⚙️', '设置'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(int index, String emoji, String label) {
    final on = _index == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _index = index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 17, height: 1.2)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    color: on ? kAccent : kDim2,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
          ],
        ),
      ),
    );
  }
}
