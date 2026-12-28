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
}
