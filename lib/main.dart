import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/services/share/share_channel.dart';
import 'package:vault_trip/views/share/share_import_screen.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/home/home_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/location/location_list_screen.dart';
import 'package:vault_trip/views/settings/settings_screen.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/home_widget/widget_sync.dart';
import 'package:vault_trip/widgets/reminders/reminder_sync.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';

final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeMode = await loadSavedThemeMode();
  final timelineZoom = await loadSavedTimelineZoom();
  final diagnostics = await loadDiagnosticsLog();
  // 「Log」開著時，全部 debugPrint 也寫進紀錄
  final originalDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    originalDebugPrint(message, wrapWidth: wrapWidth);
    if (message != null) diagnostics.log(message);
  };
  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(themeMode),
        initialTimelineZoomProvider.overrideWithValue(timelineZoom),
        diagnosticsLogProvider.overrideWithValue(diagnostics),
      ],
      child: MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeProvider);
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Vault Trip',
      themeMode: mode.materialThemeMode,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(amoled: mode == AppThemeMode.amoled),
      builder: legacyMaterialBridge,
      home: UpdateCheck(
        child: ReminderSync(
          navigatorKey: _navigatorKey,
          child: WidgetSync(
            navigatorKey: _navigatorKey,
            child: const MainPage(),
          ),
        ),
      ),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<StatefulWidget> createState() => MainPageState();
}

class MainPageState extends State<MainPage> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    // 每次分享各開一個匯入流程，疊在目前畫面上，不動到填到一半的表單
    ShareChannel().listen((text) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ShareImportScreen(sharedText: text)),
      );
    });
  }

  final List<Widget> _pages = [
    HomeScreen(),
    ItineraryListScreen(),
    LocationListScreen(),
    ShoppingListScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '首頁',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today),
            label: '行程導覽',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: '景點導覽',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_basket_outlined),
            selectedIcon: Icon(Icons.shopping_basket),
            label: '代購清單',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '設定',
          ),
        ],
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _selectedIndex = index;
          });
        },
      ),
    );
  }
}
