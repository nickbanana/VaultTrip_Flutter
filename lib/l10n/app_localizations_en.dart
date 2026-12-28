// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get testBuildBanner => 'Test build';

  @override
  String get navHome => 'Home';

  @override
  String get navItinerary => 'Itinerary';

  @override
  String get navPlaces => 'Places';

  @override
  String get navShopping => 'Shopping';

  @override
  String get navSettings => 'Settings';

  @override
  String get languageHeading => 'Language';

  @override
  String get languageHelp =>
      'Only changes the text in the app. Field names inside your notes (such as \"出發：\") and the schema are not affected.';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageZh => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get homeTitle => 'Home';

  @override
  String homeError(Object error) {
    return 'Something went wrong: $error';
  }

  @override
  String homeFirstDay(String date, String weekday) {
    return 'Day 1: $date ($weekday)';
  }

  @override
  String get homeToday => 'Today';

  @override
  String get homeTomorrow => 'Tomorrow';

  @override
  String homeUnreadableTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'are',
      one: 'is',
    );
    return '$_temp0 could not be read and $_temp1 not shown';
  }

  @override
  String homeUnreadableBody(String paths) {
    return '$paths\nPlease make sure the files are UTF-8 encoded.';
  }

  @override
  String get homeNoNotes => 'No itinerary notes found';

  @override
  String homeNotStarted(String which, String first, int left) {
    String _temp0 = intl.Intl.pluralLogic(
      left,
      locale: localeName,
      other: '$left days',
      one: '1 day',
    );
    return 'Not departed yet $which: $_temp0 until day 1 ($first)';
  }

  @override
  String homeTripEnded(String last) {
    return 'The trip is over (last day: $last)';
  }

  @override
  String homeNothingPlanned(String which) {
    return 'Nothing planned $which';
  }

  @override
  String get homeTodayInSentence => 'today';

  @override
  String get homeTomorrowInSentence => 'tomorrow';

  @override
  String weekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': 'Mon',
      '2': 'Tue',
      '3': 'Wed',
      '4': 'Thu',
      '5': 'Fri',
      '6': 'Sat',
      'other': 'Sun',
    });
    return '$_temp0';
  }

  @override
  String get welcomeTitle => 'Welcome to Vault Trip';

  @override
  String get welcomeBody =>
      'Pick a trip folder first: either your Obsidian trip folder, or an empty folder — fill in the dates and a new trip is created for you.';

  @override
  String get welcomePickFolder => 'Choose trip folder';

  @override
  String get reminderTitle => 'To-do reminders';

  @override
  String get reminderBody =>
      'A notification pops up at the time written after ⏰ in a to-do. Reminders without a JST mark follow the phone\'s current time zone and are rescheduled automatically when it changes. If you edit a to-do in Obsidian, open the app to update its notification.';

  @override
  String get reminderNoPermission =>
      'Notification permission is missing, so reminders can\'t be turned on. Allow notifications in system settings.';

  @override
  String get reminderExactOffTitle => 'Exact reminders are off';

  @override
  String get reminderExactOffBody =>
      'Reminders may arrive late, and later still when the screen is off. Allow \"Alarms & reminders\" to make them on time; an alarm icon will appear in the status bar.';

  @override
  String get reminderGoEnable => 'Turn on';

  @override
  String get reminderBatteryTitle => 'Battery optimization';

  @override
  String get reminderBatteryBody =>
      'On some phones, battery saving delays or drops reminders. Setting this app to \"Unrestricted\" is more reliable.';

  @override
  String get reminderGoSettings => 'Open settings';

  @override
  String get diagLogBody =>
      'Records all logs (including performance); use it when something goes wrong';

  @override
  String get diagPerfTitle => 'Performance';

  @override
  String get diagPerfBody =>
      'Only records performance, such as how long re-parsing the trip folder takes';

  @override
  String get diagNote =>
      'Logs stay inside the app and are never written to the trip folder; beyond about 1 MB the oldest are dropped.';

  @override
  String get diagShare => 'Share log';

  @override
  String get diagEmpty => 'No log yet';

  @override
  String get diagClear => 'Clear log';

  @override
  String get diagCleared => 'Log cleared';

  @override
  String get schemaCreated => 'schema.yml created';

  @override
  String get schemaExists =>
      'schema.yml already exists in the folder; not overwritten';

  @override
  String schemaCreateFailed(Object error) {
    return 'Couldn\'t create schema.yml: $error';
  }

  @override
  String get addFieldsTitle => 'Add missing fields';

  @override
  String addFieldsBody(String fields) {
    return 'These fields will be added to the place fields in schema.yml:\n$fields\n\nThey are only added, placed before \"備註\"; anything you changed stays. schema.yml is backed up first, and existing place notes need no changes.';
  }

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonAdd => 'Add';

  @override
  String get addFieldsNone => 'No fields need to be added';

  @override
  String addFieldsDone(String backup) {
    return 'Added; the original is backed up at $backup';
  }

  @override
  String addFieldsFailed(Object error) {
    return 'Couldn\'t add the fields: $error';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTripData => 'Trip data';

  @override
  String get settingsVaultFolder => 'Trip folder';

  @override
  String get accessLost =>
      'Access to the folder is no longer valid (revoked, or the folder was deleted or moved). Please choose the folder again.';

  @override
  String get accessLegacy =>
      'This is a file path from an older version. The app no longer needs \"all files access\"; please choose the folder again.';

  @override
  String get settingsClearPath => 'Clear folder setting';

  @override
  String get settingsSchemaHeading => 'Trip schema';

  @override
  String settingsSchemaLoadFailed(Object error) {
    return 'Couldn\'t load the schema: $error';
  }

  @override
  String get settingsDisplay => 'Display';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTimelineSize => 'Timeline size';

  @override
  String get settingsTimelineBody =>
      'The height of each hour on the day page timeline; your last choice is remembered. You can also switch it from the \"⋮\" menu at the top right of the day page.';

  @override
  String get settingsReminders => 'Reminders';

  @override
  String get settingsUpdate => 'App updates';

  @override
  String get settingsUpdateBody =>
      'The app checks Google Play for a new version when it starts. Only versions installed from Google Play can update.';

  @override
  String get settingsCheckUpdate => 'Check for updates';

  @override
  String get settingsAi => 'AI collaboration';

  @override
  String get settingsAdvanced => 'Advanced';

  @override
  String get settingsBrowseNotes => 'Browse notes';

  @override
  String get settingsBrowseNotesBody =>
      'Browse the files in the trip folder; view or copy the raw Markdown';

  @override
  String get aiGuideTitle => 'Rules for AI';

  @override
  String get aiGuideFirst =>
      'Paste into your Claude project\'s instructions; set up once';

  @override
  String get aiGuideOutdated => 'The rules have been updated; copy them again';

  @override
  String get aiGuideCurrent => 'Already copied and up to date';

  @override
  String get aiIndexTitle => 'Share trip overview';

  @override
  String get aiIndexBody =>
      'Which days, lists and wishlists exist, with links so the AI can pick';

  @override
  String get aiPasteTitle => 'Paste AI\'s changes';

  @override
  String get aiPasteBody =>
      'Copy the reply in the AI chat first, review the differences, then apply. Sharing to the app works too';

  @override
  String get themeSystem => 'Follow system';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeAmoled => 'Pure black';
}
