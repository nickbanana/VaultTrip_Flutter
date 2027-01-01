import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/locale_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/tab_provider.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/services/share/share_channel.dart';
import 'package:vault_trip/views/share/share_import_screen.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/home/home_screen.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/location/location_list_screen.dart';
import 'package:vault_trip/views/settings/settings_screen.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/widgets/home_widget/widget_sync.dart';
import 'package:vault_trip/widgets/reminders/reminder_sync.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

final GlobalKey<MainPageState> _mainPageKey = GlobalKey<MainPageState>();

void _openPage(Route<void> route) => _mainPageKey.currentState?.openPage(route);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeMode = await loadSavedThemeMode();
  final timelineZoom = await loadSavedTimelineZoom();
  final dayViewMode = await loadSavedDayViewMode();
  final language = await loadSavedLanguage();
  final diagnostics = await loadDiagnosticsLog();
  // 「Log」開著時，全部 debugPrint 也寫進紀錄
  final originalDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    originalDebugPrint(message, wrapWidth: wrapWidth);
    if (message != null) diagnostics.log(message);
  };
  errorSink = diagnostics.error;
  recordUncaughtErrors();
  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(themeMode),
        initialLanguageProvider.overrideWithValue(language),
        initialTimelineZoomProvider.overrideWithValue(timelineZoom),
        initialDayViewModeProvider.overrideWithValue(dayViewMode),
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
      title: 'Vault Trip',
      // 介面語言：繁體中文（預設）與英文；日期、時間選擇器這些內建元件跟著換。
      // 繁中不寫成 zh_Hant_TW：日期資料沒有這個代碼，會退回 zh（週一排在最前面）
      locale: ref.watch(languageProvider).locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveAppLocale,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      themeMode: mode.materialThemeMode,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(amoled: mode == AppThemeMode.amoled),
      // 內建的 DEBUG 角標換成看得懂的
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        activeL10n = AppLocalizations.of(context);
        final app = legacyMaterialBridge(context, child);
        return kDebugMode ? _TestBuildBanner(child: app) : app;
      },
      home: UpdateCheck(
        child: ReminderSync(
          openPage: _openPage,
          child: WidgetSync(
            openPage: _openPage,
            child: MainPage(key: _mainPageKey),
          ),
        ),
      ),
    );
  }
}

/// 測試版（debug 建置，applicationId 有 `.e2e`）的角標，和正式版分得出來
class _TestBuildBanner extends StatelessWidget {
  final Widget child;
  const _TestBuildBanner({required this.child});

  @override
  Widget build(BuildContext context) => Banner(
    message: AppLocalizations.of(context).testBuildBanner,
    location: BannerLocation.topEnd,
    color: const Color(0xFFB71C1C),
    child: child,
  );
}

/// 主畫面：底部導覽列與五個分頁。
///
/// 每個分頁有自己的 Navigator，從分頁點進去的瀏覽頁（行程、單日頁、景點、搜尋…）
/// 開在分頁裡，導覽列一直都在。編輯、匯出、出示這類要整頁的畫面與底部面板，
/// 用 `rootNavigator: true`（`useRootNavigator: true`）開在最外層，蓋住導覽列。
class MainPage extends ConsumerStatefulWidget {
  const MainPage({super.key});

  @override
  ConsumerState<MainPage> createState() => MainPageState();
}

class MainPageState extends ConsumerState<MainPage> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    // 每次分享各開一個匯入流程，疊在目前畫面上，不動到填到一半的表單
    ShareChannel().listen((text) {
      if (!mounted) return;
      if (hasAiReply(text)) {
        _openAi(AiApplyScreen.route(text));
        return;
      }
      final aiLink = findAiLinkInText(text);
      if (aiLink != null) {
        _openAi(AiProvideScreen.route(aiLink));
        return;
      }
      _closeAi(const {AiProvideScreen.routeName});
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ShareImportScreen(sharedText: text)),
      );
    }, onLink: _openAiLink);
  }

  /// 點了 AI 給的連結：開「提供給 AI」
  void _openAiLink(Uri uri) {
    final link = parseAiLink(uri);
    if (mounted && link != null) _openAi(AiProvideScreen.route(link));
  }

  /// 和 AI 來回好幾次時換成最新的一頁，不疊起來
  void _openAi(Route<void> route) {
    _closeAi(const {AiProvideScreen.routeName, AiApplyScreen.routeName});
    Navigator.of(context).push(route);
  }

  /// 關掉最上面叫 [names] 的畫面。從別處開新頁前先關掉「提供給 AI」，
  /// 返回時才不會又看到它；「套用 AI 的修改」可能勾到一半，要留著。
  void _closeAi(Set<String> names) =>
      Navigator.of(context).popUntil((r) => !names.contains(r.settings.name));

  // 不用 const：切回分頁時第一頁要重建，見 [_Tab.shown]
  final List<_Tab> _tabs = [
    _Tab(() => HomeScreen()),
    _Tab(() => ItineraryListScreen()),
    _Tab(() => LocationListScreen()),
    _Tab(() => ShoppingListScreen()),
    _Tab(() => SettingsScreen()),
  ];

  @override
  void dispose() {
    for (final tab in _tabs) {
      tab.shown.dispose();
    }
    super.dispose();
  }

  /// 從 app 外面（通知、桌面小工具）開一頁：開在目前的分頁裡。
  /// 上面有整頁的畫面或面板時疊在它上面，才看得到，也不動到填到一半的表單。
  void openPage(Route<void> route) {
    _closeAi(const {AiProvideScreen.routeName});
    final root = Navigator.of(context);
    final tab = _tabs[_selectedIndex].navigator.currentState;
    (root.canPop() || tab == null ? root : tab).push(route);
  }

  void _select(int index) {
    final tab = _tabs[index];
    if (index == _selectedIndex) {
      tab.popToFirst();
      return;
    }
    setState(() => _selectedIndex = index);
    tab.shown.value++;
  }

  Widget _tabView(int index) {
    final tab = _tabs[index];
    final active = index == _selectedIndex;
    // 沒開過的分頁先不建立
    if (!active && tab.navigator.currentState == null) {
      return const SizedBox.shrink();
    }
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: ExcludeFocus(
          excluding: !active,
          child: HeroMode(
            enabled: active,
            child: NavigatorPopHandler(
              enabled: active,
              onPopWithResult: (_) => tab.navigator.currentState?.maybePop(),
              child: Navigator(
                key: tab.navigator,
                onGenerateRoute: (settings) => MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => ValueListenableBuilder(
                    valueListenable: tab.shown,
                    builder: (_, _, _) => tab.page(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tabRequestProvider, (_, request) {
      if (request != null && request.index != _selectedIndex) {
        _select(request.index);
      }
    });
    // 換了旅途資料夾：分頁裡開著的還是舊資料夾的筆記，全部回到第一頁
    ref.listen(settingsProvider.select((s) => s.value?.vaultPath), (old, _) {
      if (old == null) return;
      for (final tab in _tabs) {
        tab.popToFirst();
      }
    });
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      // 分頁自己的訊息區：提示顯示在分頁的頁面裡，右下角的按鈕才會讓開。
      // 用最外層的會顯示在這個 Scaffold，蓋住分頁裡的按鈕
      body: ScaffoldMessenger(
        key: tabMessengerKey,
        child: Stack(
          fit: StackFit.expand,
          children: [for (var i = 0; i < _tabs.length; i++) _tabView(i)],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: l10n.navHome,
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today),
            label: l10n.navItinerary,
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: l10n.navPlaces,
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_basket_outlined),
            selectedIcon: Icon(Icons.shopping_basket),
            label: l10n.navShopping,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: l10n.navSettings,
          ),
        ],
        selectedIndex: _selectedIndex,
        onDestinationSelected: _select,
      ),
    );
  }
}

/// 底部導覽的一個分頁
class _Tab {
  /// 分頁的第一頁
  final Widget Function() page;
  final navigator = GlobalKey<NavigatorState>();

  /// 每次切到這個分頁就加一，讓第一頁重建（首頁的「今天」才會是最新的）
  final shown = ValueNotifier(0);

  _Tab(this.page);

  void popToFirst() =>
      navigator.currentState?.popUntil((route) => route.isFirst);
}
