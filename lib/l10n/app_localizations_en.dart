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
      'Errors are always recorded, even with both switches off. Logs stay inside the app and are never written to the trip folder; beyond about 1 MB the oldest are dropped.';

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
      'Paste into your AI project\'s instructions; set up once';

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

  @override
  String get updateUnsupportedPlatform =>
      'In-app updates aren\'t supported on this platform';

  @override
  String get updateCheckFailed =>
      'Couldn\'t check for updates. In-app updates only work for versions installed from Google Play.';

  @override
  String get updateUpToDate => 'You\'re on the latest version';

  @override
  String get updateAvailable => 'A new version is available';

  @override
  String get updateAction => 'Update';

  @override
  String get updateFailed => 'Update failed. Please try again later';

  @override
  String get updateDownloaded => 'The new version has been downloaded';

  @override
  String get updateRestart => 'Restart';

  @override
  String get updateInstallFailed =>
      'Couldn\'t install the update. Please try again later';

  @override
  String get searchHint => 'Search itinerary, places, to-dos, notes';

  @override
  String get searchClear => 'Clear';

  @override
  String get searchPrompt => 'Enter keywords, separated by spaces';

  @override
  String get searchNoResults => 'Nothing found';

  @override
  String get searchCollapse => 'Collapse';

  @override
  String get shareNoCoordinates =>
      'Couldn\'t get coordinates; please add them manually';

  @override
  String get shareAddPlace => 'Add place';

  @override
  String get shareUnsupported =>
      'Only shares from Google Maps and Tabelog are supported';

  @override
  String get shareChooseFolderFirst => 'Choose a trip folder first';

  @override
  String get shareParsing => 'Reading…';

  @override
  String get shareNoPlaceList => 'No place list yet; create one first';

  @override
  String get shareThisPlace => 'this place';

  @override
  String get shareCreateList => 'Create new list';

  @override
  String get shareListNotFound =>
      'Couldn\'t find the list that was just created';

  @override
  String get shareListName => 'List name';

  @override
  String get shareWhichFolder => 'Which folder';

  @override
  String get shareRootFolder => '(root)';

  @override
  String get commonCreate => 'Create';

  @override
  String get newTripDates => 'Departure and return dates';

  @override
  String get newTripRateNotFound =>
      'Couldn\'t find the exchange rate. Enter it yourself, or leave it blank and fill it in later in settings';

  @override
  String get newTripNumberAboveZero => 'Enter a number greater than 0';

  @override
  String get newTripPickDates => 'Pick the dates first';

  @override
  String get newTripAreaBadName =>
      'The area name can\'t be used as a file name';

  @override
  String get newTripCurrencyMissing => 'Currency is not filled in';

  @override
  String get newTripRateInvalid => 'The exchange rate isn\'t a valid number';

  @override
  String get newTripNameMissing => 'Trip name is not filled in';

  @override
  String get newTripNameBadName =>
      'The trip name can\'t be used as a file name';

  @override
  String get newTripCreate => 'Create trip';

  @override
  String get newTripIntro =>
      'This folder is empty. Fill this in and the notes will be created for you; you can edit them in Obsidian later.';

  @override
  String get newTripDate => 'Dates';

  @override
  String get newTripPickRange => 'Pick departure and return dates';

  @override
  String get newTripAreas => 'Areas to visit (optional)';

  @override
  String get newTripAreasHelp =>
      'One place list per area; you can add more later';

  @override
  String get newTripExpenseCurrency => 'Expense currency';

  @override
  String get newTripConvertTo =>
      'Convert to (leave the same to skip conversion)';

  @override
  String get newTripItineraryNotes => 'Itinerary notes';

  @override
  String get newTripOnePerDay => 'One per day';

  @override
  String get newTripOnePerDayHelp =>
      'Editing different days on phone and computer won\'t conflict';

  @override
  String get newTripOneForTrip => 'One for the whole trip';

  @override
  String get newTripOneForTripHelp => 'You can read it all at once in Obsidian';

  @override
  String get newTripName => 'Trip name (used as the file name)';

  @override
  String get newTripWillCreate => 'Will create';

  @override
  String get newTripLoading => 'Loading…';

  @override
  String get newTripSeeSample => 'See a sample';

  @override
  String get newTripRetry => 'Try again';

  @override
  String get newTripUpdating => 'Updating…';

  @override
  String get newTripFetchLatest => 'Fetch latest';

  @override
  String get newTripOther => 'Other';

  @override
  String get newTripCurrencyHint =>
      'Currency (e.g. British pound, or code GBP)';

  @override
  String searchShowAll(int count) {
    return 'Show all $count';
  }

  @override
  String shareReadFailed(Object error) {
    return 'Couldn\'t read the notes: $error';
  }

  @override
  String shareWhichList(String place) {
    return 'Which list should \"$place\" be added to?';
  }

  @override
  String shareNearest(String distance) {
    return 'Nearest · $distance';
  }

  @override
  String shareCreateListFailed(Object error) {
    return 'Couldn\'t create the list: $error';
  }

  @override
  String distanceMeters(int meters) {
    return '$meters m';
  }

  @override
  String distanceKm(String km) {
    return '$km km';
  }

  @override
  String newTripMaxDays(int days) {
    return 'At most $days days';
  }

  @override
  String newTripDayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '($_temp0)';
  }

  @override
  String newTripWillCreateFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return 'Will create $_temp0';
  }

  @override
  String newTripRetryNote(String error) {
    return '$error\nTrying again continues with what wasn\'t created; existing files are not overwritten.';
  }

  @override
  String newTripCreating(int done, String total) {
    return 'Creating $done/$total';
  }

  @override
  String newTripRateLabel(String from, String to) {
    return '1 $from = how many $to (leave blank to skip conversion)';
  }

  @override
  String get countdownBefore => 'Until departure';

  @override
  String get countdownDays => 'days';

  @override
  String get expenseAdd => 'Add expense';

  @override
  String get expensePickDate => 'Pick date';

  @override
  String get todoWhichItinerary => 'Add to which itinerary?';

  @override
  String get todoSectionTitle => 'To-dos';

  @override
  String get todoEmpty => 'No to-dos yet.';

  @override
  String get todoAdd => 'Add to-do';

  @override
  String get discardTitle => 'Discard changes?';

  @override
  String get discardKeepEditing => 'Keep editing';

  @override
  String get discardConfirm => 'Discard';

  @override
  String get exportMenuTooltip => 'Export or share with AI';

  @override
  String get exportMenuAi => 'Share with AI';

  @override
  String get searchFabLabel => 'Search';

  @override
  String get moreActions => 'More actions';

  @override
  String get viewSource => 'View source';

  @override
  String get pathNotChosen => 'Not chosen';

  @override
  String get folderNoSchemaTitle => 'schema.yml not found';

  @override
  String get folderCreateSchema => 'Create schema.yml';

  @override
  String get folderNotNow => 'Not now';

  @override
  String get schemaStatusNoFolder =>
      'No trip folder chosen; the built-in schema is in use.';

  @override
  String get schemaStatusMissing =>
      'There is no schema.yml in the folder; the built-in schema is in use.';

  @override
  String get schemaStatusCreate => 'Create schema.yml in the folder';

  @override
  String get schemaEdit => 'Edit schema';

  @override
  String get timeTidyTitle => 'Tidy time formats';

  @override
  String get selectAllNone => 'Select all / none';

  @override
  String get placesEmpty =>
      'No place notes found.\nMake sure your notes follow the place list template.';

  @override
  String get placesAll => 'All';

  @override
  String get placesFillCoordinates => 'Fill in coordinates one by one';

  @override
  String get missingCoordsTitle => 'Fill in missing coordinates';

  @override
  String get missingCoordsNoFields =>
      'This schema\'s places have no latitude/longitude fields, so coordinates can\'t be filled in.';

  @override
  String get missingCoordsAllDone => 'Every place has coordinates.';

  @override
  String get coordsPlaceChanged =>
      'This place was just changed. Go back to the list, refresh, and try again';

  @override
  String get coordsFileChanged =>
      'The file was just modified. Please try again';

  @override
  String get mapPickerTitle => 'Pick a location on the map';

  @override
  String get mapPickerHint => 'Drag the map so the pin points at the spot';

  @override
  String get mapPickerUse => 'Use this location';

  @override
  String get mapTapForDetails => 'Tap here for details';

  @override
  String get mapTapToAddToDay => 'Tap here to add to the day';

  @override
  String get mapNoData => 'No map data';

  @override
  String get mapPlaceLocation => 'Place location';

  @override
  String get mapNoDataHere => 'No map data for this area';

  @override
  String get mapOpenGoogleFailed => 'Couldn\'t open Google Maps';

  @override
  String get mapOpenFailed => 'Couldn\'t open the map';

  @override
  String get mapOpen => 'Open map';

  @override
  String get viewerCopied => 'Markdown copied';

  @override
  String get viewerShare => 'Share';

  @override
  String get viewerCopyMarkdown => 'Copy Markdown';

  @override
  String get viewerShareText => 'Share Markdown text';

  @override
  String get viewerShareFile => 'Share .md file';

  @override
  String get markdownImage => 'Image';

  @override
  String get saveFailed => 'Couldn\'t save';

  @override
  String get todoAddFailed => 'Couldn\'t add the to-do';

  @override
  String get leaveReminderNeedsTime =>
      'A leave-by reminder needs the item to have a start time, and the day needs a date';

  @override
  String get leaveReminderAddFailed => 'Couldn\'t add the leave-by reminder';

  @override
  String get addFailed => 'Couldn\'t add';

  @override
  String get dayGone => 'This day no longer exists.';

  @override
  String get dayPrevious => 'Previous day';

  @override
  String get dayNext => 'Next day';

  @override
  String get showModeTitle => 'Show mode';

  @override
  String get dayExport => 'Export this day';

  @override
  String get commonMore => 'More';

  @override
  String get dayPostpone => 'Postpone the rest of the day';

  @override
  String get dayWholeNote => 'Whole note';

  @override
  String get itemAdd => 'Add item';

  @override
  String get dayNoItems => 'No items on this day yet.';

  @override
  String get commonDelete => 'Delete';

  @override
  String get editBlockMode => 'Block editor';

  @override
  String get editShowSource => 'Show source';

  @override
  String get commonSave => 'Save';

  @override
  String get editCitePlace => 'Cite place';

  @override
  String get editSortByTime => 'Sort by time';

  @override
  String get editDayMarkdown => 'This day\'s itinerary (Markdown)';

  @override
  String get editBlockMarkdown => 'This block\'s content (Markdown)';

  @override
  String get thisDay => 'this day';

  @override
  String get thisBlock => 'this block';

  @override
  String get editSetTime => 'Set time';

  @override
  String get editTimeOverlap => 'Overlaps with another item\'s time';

  @override
  String get editMoveUp => 'Move up';

  @override
  String get editMoveDown => 'Move down';

  @override
  String get editIndent => 'Indent';

  @override
  String get editOutdent => 'Outdent';

  @override
  String get editChangePlace => 'Change place';

  @override
  String get editItem => 'Item';

  @override
  String get editKeptAsIs => 'Kept as is';

  @override
  String get editBlockDuplicated =>
      'This block appears more than once in the file; please edit it in Obsidian';

  @override
  String get itemEdit => 'Edit item';

  @override
  String get itemChoosePlace => 'Choose place (optional)';

  @override
  String get itemClearPlace => 'Clear place';

  @override
  String get itemTitle => 'Title';

  @override
  String get itemTitleOptional =>
      'Title (optional; the place name is used if left blank)';

  @override
  String get itemAllDay => 'All day';

  @override
  String get itemNoTime => 'No time';

  @override
  String get itemNoEndTime => 'End time not set';

  @override
  String get itemNotes => 'Notes';

  @override
  String get itemNotesHelp =>
      'One point per line; extra leading spaces make a sub-item; insert places with \"Cite place\"';

  @override
  String get itemAddExpense => 'Add an expense';

  @override
  String get itemDelete => 'Delete this item';

  @override
  String get tripExportAll => 'Export the whole itinerary';

  @override
  String get todoEnableTitle => 'Enable to-dos';

  @override
  String get todoEnableBody =>
      'The trip folder\'s schema.yml has no to-do section yet';

  @override
  String get commonEnable => 'Enable';

  @override
  String get enableFailed => 'Couldn\'t enable';

  @override
  String get dayNew => 'Add a day';

  @override
  String get dayDelete => 'Delete this day';

  @override
  String get dayNewWhich => 'Which day to add?';

  @override
  String get dayAddFailed => 'Can\'t add';

  @override
  String get dayEmpty => 'This day has no content.';

  @override
  String get dayDeleteFailed => 'Can\'t delete';

  @override
  String get wishlistTitle => 'Wishlist';

  @override
  String get itineraryExport => 'Export itinerary';

  @override
  String get listModeList => 'List view';

  @override
  String get listModeCalendar => 'Calendar view';

  @override
  String get itineraryEmpty =>
      'No itinerary notes found.\nAdd the first day, or check that your notes follow the itinerary template.';

  @override
  String get itineraryUndated => 'Itineraries without a recognizable date';

  @override
  String get itineraryWhole => 'Whole';

  @override
  String get itineraryNoItems => 'No items yet';

  @override
  String get wishNew => 'Add wishlist trip';

  @override
  String get commonSaving => 'Saving…';

  @override
  String get wishName => 'Name';

  @override
  String get wishArea => 'Area (optional)';

  @override
  String get wishAreaHelp =>
      'When places are chosen, the area follows the list they\'re in';

  @override
  String get wishNotes => 'Notes (optional)';

  @override
  String get wishPlaces => 'Places to visit';

  @override
  String get commonRemove => 'Remove';

  @override
  String get wishTypePlace => 'Type a name for places that don\'t exist yet';

  @override
  String get wishPickFromList => 'Pick from the place list';

  @override
  String get rescheduleLeaveKept =>
      ', the leave-by reminder was not deleted; please check it';

  @override
  String get wishPickDayFailed => 'Couldn\'t choose this day';

  @override
  String get rescheduleOriginalDay => 'the original day';

  @override
  String get rescheduleLeaveNotMoved =>
      ', the leave-by reminder wasn\'t changed along with it; please check it';

  @override
  String get moveDayFailed => 'Couldn\'t move to another day';

  @override
  String get returnToWishlistFailed => 'Couldn\'t return to the wishlist';

  @override
  String get postponeNoUpcoming => 'No items left to start today';

  @override
  String get postponeNoTimed => 'This day has no items with a time';

  @override
  String get rescheduleLeaveNotChanged =>
      ', a leave-by reminder wasn\'t changed along with it; please check it';

  @override
  String get postponeFailed => 'Couldn\'t postpone';

  @override
  String get shoppingCreateNoteFailed =>
      'Couldn\'t create the shopping list note';

  @override
  String get shoppingNothingToMove =>
      'No shopping items in the itinerary notes can be moved';

  @override
  String get moveFailed => 'Couldn\'t move';

  @override
  String get shoppingMoveFromItinerary =>
      'Move shopping items from itinerary notes into the shopping list note';

  @override
  String get commonNew => 'Add';

  @override
  String get shoppingByClient => 'Client';

  @override
  String get shoppingByPlace => 'Place';

  @override
  String get shoppingByDate => 'Date';

  @override
  String get shoppingUnboughtFirst => 'Unbought first';

  @override
  String get commonAll => 'All';

  @override
  String get shoppingUnbought => 'Unbought';

  @override
  String get shoppingBought => 'Bought';

  @override
  String get shoppingUnreceived => 'Unpaid';

  @override
  String get shoppingNoSection => 'This schema has no shopping section.';

  @override
  String get shoppingNoMatches => 'No matching shopping items.';

  @override
  String get shoppingSettle => 'Settle up';

  @override
  String get shoppingReceivedUndo => 'Paid (tap to mark unpaid)';

  @override
  String get shoppingUnreceivedMark => 'Unpaid (tap to mark paid)';

  @override
  String get shoppingPickCandidate => 'Pick a candidate place to open';

  @override
  String get settleRateUpdateFailed =>
      'Update failed; keeping the existing rate';

  @override
  String get settleMarkTitle => 'Mark as paid?';

  @override
  String get settleMark => 'Mark as paid';

  @override
  String get settleMarked => 'Marked as paid';

  @override
  String get settleNoBought => 'No bought items.';

  @override
  String get settleFee => 'Fee (%)';

  @override
  String get settleEnterNumber => 'Enter a number';

  @override
  String get settleShowRates => 'Show exchange rate and fee';

  @override
  String get settleShowRatesHelp =>
      'Turn off to share only the total and the amount due';

  @override
  String get settleShareContent => 'What to share';

  @override
  String get settleNoneSelected => 'No items selected yet.';

  @override
  String get settleInvalidNumbers =>
      'The exchange rate or fee isn\'t a valid number.';

  @override
  String get settleReceivedMark =>
      'Money received: mark the selected items as paid';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonCopied => 'Copied';

  @override
  String get settleNoActual =>
      'No actual price entered, so it isn\'t counted. Tap to add it';

  @override
  String get settleReceived => 'Paid';

  @override
  String get showModeEmpty =>
      'Nothing to show for this day.\nStays, transport, cited places and flights appear here.';

  @override
  String get showModeFlights => 'Flights';

  @override
  String get showModeTapToZoom => 'Tap a line to enlarge it full screen';

  @override
  String get todoNothingToMigrate => 'No checklist items to move in';

  @override
  String get moveInFailed => 'Couldn\'t move in';

  @override
  String get leaveTimePassed =>
      'That leave-by time has already passed, so no reminder was added';

  @override
  String get leaveReminderAdded => 'Leave-by reminder to-do added';

  @override
  String get wishChooseFolder => 'Choose folder';

  @override
  String get wishOnlyUnscheduled => 'Only unscheduled';

  @override
  String get wishAllScheduled => 'Every wishlist trip has been scheduled.';

  @override
  String get wishScheduleToDay => 'Schedule to a day';

  @override
  String get expenseNoItem => '(no item)';

  @override
  String get expenseTotal => 'Total';

  @override
  String get mapDayRoute => 'Route for the day';

  @override
  String get mapWalking => 'Walking';

  @override
  String get mapDriving => 'Driving';

  @override
  String get mapOpenDayRoute => 'Open the day\'s route in Google Maps';

  @override
  String get mapNextStopTransit => 'To the next stop (public transit)';

  @override
  String get mapHotelTransit => 'To tonight\'s hotel (public transit)';

  @override
  String get placeNoCoords => 'No coordinates';

  @override
  String get mapPickPoint => 'Pick point';

  @override
  String get nearbyHelp =>
      'Places not scheduled on any day; expand to also mark them on the day\'s map';

  @override
  String get pickDayNone => 'No days to add to yet (the itinerary needs dates)';

  @override
  String get plansAdopt => 'Adopt';

  @override
  String get dayOtherInfo => 'Other info';

  @override
  String get dayStayTonight => 'Tonight\'s stay';

  @override
  String get dayStayPast => '(past)';

  @override
  String get timelineList => 'List';

  @override
  String get timelineTimeline => 'Timeline';

  @override
  String get commonEdit => 'Edit';

  @override
  String get moreOperations => 'More actions';

  @override
  String get moveToOtherDay => 'Move to another day';

  @override
  String get returnToWishlist => 'Return to wishlist';

  @override
  String get postponeFromHere => 'Postpone starting from this item';

  @override
  String get pickThisDay => 'Pick this day and remove it from the others';

  @override
  String get navigateTransit => 'Navigate (public transit)';

  @override
  String get plansBackup => 'Backup plan';

  @override
  String get leaveReminder => 'Leave-by reminder';

  @override
  String get commonClose => 'Close';

  @override
  String get plansSwitchTo => 'Switch to this';

  @override
  String get todoShort => 'To-do';

  @override
  String get transportToday => 'Today\'s transport';

  @override
  String get transportDeparture => 'Departure';

  @override
  String get transportArrival => 'Arrival';

  @override
  String get leadSheetTitle => 'How long before leaving should it remind you?';

  @override
  String get expenseAmount => 'Amount';

  @override
  String get expenseItemOptional => 'Item (optional)';

  @override
  String get calendarPrevMonth => 'Previous month';

  @override
  String get calendarToday => 'Back to today';

  @override
  String get calendarNextMonth => 'Next month';

  @override
  String get calendarTapHint => 'Tap a date to see that day\'s itinerary';

  @override
  String get calendarNoItinerary => 'No itinerary on this day';

  @override
  String get moveDayLeaveDeleted => 'The leave-by reminder will be deleted';

  @override
  String get newDayCreateFile => 'Create a new file';

  @override
  String get pickOneRemoveFrom => 'Remove from other days:';

  @override
  String get pickOneLeaveDeleted => 'The leave-by reminder will be deleted too';

  @override
  String get pickOneNothingToRemove => 'Nothing to remove';

  @override
  String get placePickerSearch => 'Search places, blocks or lists';

  @override
  String get placePickerNone => 'There are no places in the trip to cite yet';

  @override
  String get placePickerNoMatch => 'No matching places';

  @override
  String get placePickerListHint =>
      'You\'ll be reminded for any place from this list that the itinerary passes';

  @override
  String get postponePreselect =>
      'Items marked as tentative time are pre-checked; check the others yourself';

  @override
  String get postponeCustom => 'Custom';

  @override
  String get postponeNoneSelected => 'Nothing selected to postpone';

  @override
  String get postponeHasBackup => 'Has backup plan';

  @override
  String get shopEditNoPlaceList =>
      'The trip has no place list yet, so places can\'t be added';

  @override
  String get shopEditWhichPlaceList => 'Add to which place list?';

  @override
  String get shopEditWithNotes => ', along with the notes below it';

  @override
  String get shopEditDeleteTitle => 'Delete this shopping item?';

  @override
  String get shopEditTitle => 'Edit shopping item';

  @override
  String get shopAddTitle => 'Add shopping item';

  @override
  String get shopItemName => 'Item name';

  @override
  String get shopClientHint => 'Client (blank means yourself)';

  @override
  String get shopQuantity => 'Quantity';

  @override
  String get shopBudget => 'Budget per item';

  @override
  String get shopActual => 'Paid per item';

  @override
  String get shopPlaceMulti => 'Place (you can add several candidates)';

  @override
  String get shopPickPlace => 'Pick place';

  @override
  String get placeAdd => 'Add place';

  @override
  String get shopPlannedDate => 'Planned purchase date';

  @override
  String get shopDateUndecided => 'Date not decided';

  @override
  String get shopClearDate => 'Clear date';

  @override
  String get shopUrls => 'Reference URLs (one per line)';

  @override
  String get shopNote => 'Note';

  @override
  String get shopImages => 'Images';

  @override
  String get shopImageGallery => 'Choose from gallery';

  @override
  String get shopImageCamera => 'Take photo';

  @override
  String get shopImageRemove => 'Remove image';

  @override
  String shopImageFailed(int count) {
    return '$count image(s) could not be read and were not added';
  }

  @override
  String get shopImagePickFailed => 'Could not open the gallery or camera';

  @override
  String get shopImageSaveFailed =>
      'Images could not be saved; the item was not changed';

  @override
  String get commonSelectAll => 'Select all';

  @override
  String get commonNoContent => '(empty)';

  @override
  String get shopMigrateOldStyle => 'Old style (no checkbox)';

  @override
  String get timeStart => 'Start';

  @override
  String get timeEnd => 'End';

  @override
  String get timeNotSet => 'Not set';

  @override
  String get timeClearEnd => 'Clear end time';

  @override
  String get timeEndNextDay =>
      'The end is earlier than the start, so it counts as ending the next day';

  @override
  String get commonDone => 'Done';

  @override
  String get todoPhoneZone => 'Phone time zone';

  @override
  String get todoAddPhoneAlarm => 'Add to phone alarm';

  @override
  String get alarmWithin24h => 'Alarms can only be set within 24 hours';

  @override
  String get todoReminderNone => 'Reminder: none';

  @override
  String get todoClearReminder => 'Clear reminder';

  @override
  String get todoContent => 'To-do';

  @override
  String get todoStartDate => 'Start date';

  @override
  String get todoDueDate => 'Due date';

  @override
  String get todoStartAfterDue => 'The start date is after the due date';

  @override
  String get todoMigrateDueNone => 'Add a due date to items without one: none';

  @override
  String get todoMigrateNoDue => 'Don\'t add a due date';

  @override
  String get expenseByCategory => 'By category';

  @override
  String get wishFolderTitle => 'Choose the wishlist folder';

  @override
  String get wishFolderHelp => 'Each file is one wishlist trip';

  @override
  String get wishFolderNone => 'The trip has no folders';

  @override
  String get wishChangeFolder => 'Change folder';

  @override
  String get wishReturnLeaveDeleted =>
      'The leave-by reminder will be deleted too';

  @override
  String get wishScheduleHelp =>
      'The original file isn\'t changed; that day just gets one line linking back to it';

  @override
  String get wishPickDay => 'Pick a day';

  @override
  String get wishWhichPlaces =>
      'Which places to bring (only places with links show on the day\'s map and trigger shopping reminders)';

  @override
  String get wishScheduleThisDay => 'Schedule to this day';

  @override
  String get placeBadCoords => 'Couldn\'t recognize the coordinates';

  @override
  String get placeDuplicate => 'This place is already in the list';

  @override
  String get placeAddAnyway => 'Add anyway';

  @override
  String get placeSaveAgain =>
      'The file was just modified. Please press Save again';

  @override
  String get placeCoordsOrUrl => 'Coordinates or a URL containing coordinates';

  @override
  String get placeEdit => 'Edit place';

  @override
  String get placeSection => 'Section';

  @override
  String get placeNameRequired => 'Name (required)';

  @override
  String get placeNoUrl => 'No URL provided';

  @override
  String get placeNoName => 'Unnamed';

  @override
  String get placeOpenUrl => 'Open URL';

  @override
  String get blockEmpty => 'This block has no content.';

  @override
  String get cantRead => 'Can\'t read';

  @override
  String get aiApplyClipboardEmpty =>
      'The clipboard is empty. Copy the reply in the AI chat first, then come back and paste.';

  @override
  String get aiApplyAllRemoved => 'Everything was removed; nothing to apply.';

  @override
  String get aiApplyWriting => 'Writing…';

  @override
  String get aiApplyNoneSelected => 'Nothing selected to apply';

  @override
  String get aiApplyTitle => 'Apply AI\'s changes';

  @override
  String get aiApplyRemoveFromList =>
      'Remove from the list (the note isn\'t deleted)';

  @override
  String get aiApplyNoChange => 'No changes';

  @override
  String get aiApplyPutIn => 'Put in';

  @override
  String get aiApplyCategory => 'Category';

  @override
  String get aiApplyCreateNote => 'Create new note';

  @override
  String get aiApplyNewFileName => 'New note\'s file name';

  @override
  String get aiApplyUndoAll => 'Undo all';

  @override
  String get aiApplyUndo => 'Undo';

  @override
  String get aiApplyChangedRecheck =>
      'The note was just modified and nothing was written. Below are the latest differences; please review them again.';

  @override
  String get aiProvideLoading => 'Loading…';

  @override
  String get aiProvideStayFlightTransport =>
      'Include that day\'s stays, flights and transport';

  @override
  String get aiProvidePlaceDetails =>
      'Include the addresses and notes of cited places';

  @override
  String get aiProvideHideCodesNote =>
      'Only codes written after a field name are hidden; codes inside other text are not, so check before sending. After sending, the other app takes over.';

  @override
  String get aiProvideLongUseFile =>
      'The content is long; \"Share file\" or \"Download file\" is recommended';

  @override
  String get aiProvideCopiedPaste => 'Copied; go back to the AI and paste';

  @override
  String get aiProvideShareFile => 'Share file';

  @override
  String get commonSelectNone => 'Select none';

  @override
  String get exportOnlyThisTrip => 'Only this itinerary';

  @override
  String get exportRestoreDefaults => 'Restore defaults';

  @override
  String get exportTime => 'Time';

  @override
  String get exportBackupFlights => 'Backup flights';

  @override
  String get exportOtherBlocks => 'Other blocks';

  @override
  String get exportOtherBlocksHelp =>
      'The parts of flights, transport, stays and notes that mention this day';

  @override
  String get exportConfirmCodes => 'Booking and confirmation codes';

  @override
  String get exportExpenses => 'Expenses';

  @override
  String get exportAllItemsAtEnd => 'All items at the end';

  @override
  String get exportItemsPlannedToday => 'Items planned for this day';

  @override
  String get exportShoppingAmounts => 'Shopping amounts (budget, paid)';

  @override
  String get exportPlaceAddress => 'Places with address and map link';

  @override
  String get exportAllPlans => 'List all plans';

  @override
  String get exportAllPlansHelp =>
      'When off, plans other than the adopted one are left out';

  @override
  String get exportPickOneDay => 'Pick at least one day.';

  @override
  String get schemaEditorChanged =>
      'schema.yml was just changed by another program. Go back and re-enter to try again';

  @override
  String get schemaEditSectionTitle => 'Section title';

  @override
  String get schemaEditTitleBlank => 'The title can\'t be blank';

  @override
  String get schemaEditSectionDup => 'A section with this name already exists';

  @override
  String get schemaEditRenameSectionHelp =>
      'After renaming, the titles in existing notes can be changed too.';

  @override
  String get schemaEditFieldLabel => 'Field label';

  @override
  String get schemaEditFieldDup => 'A field with this name already exists';

  @override
  String get schemaEditRenameFieldHelp =>
      'Only the label changes; after renaming, the field lines in existing notes can be changed too.';

  @override
  String get schemaEditorNone =>
      'There\'s no schema.yml to edit. Create one in settings first, or fix the file.';

  @override
  String get schemaEditDayItems => 'Day items';

  @override
  String get schemaEditTimeSeparator => 'Separator after the leading time';

  @override
  String get schemaEditTidyTitle => 'Tidy time formats in existing itineraries';

  @override
  String get schemaEditRate => 'Expense exchange rate';

  @override
  String get schemaEditNoRate => 'No exchange rate set; no conversion';

  @override
  String get schemaEditNewNoteLocation => 'Location of new notes';

  @override
  String get schemaEditNoLocation => 'Not set; decided from existing notes';

  @override
  String get schemaEditTopLevel => 'Top level';

  @override
  String get schemaEditItinerarySections => 'Itinerary note sections';

  @override
  String get schemaEditPlaceSections => 'Place list sections';

  @override
  String get schemaEditPlaceFields => 'Place item fields';

  @override
  String get schemaEditorIntro =>
      'Section titles and field labels can be renamed (tap one); other settings are view-only for now and will become editable over time.';

  @override
  String get schemaTypeItemList => 'Item list';

  @override
  String get schemaTypeFreeText => 'Free text';

  @override
  String get schemaEditFolder => 'Folder';

  @override
  String get schemaEditFolderCreated =>
      'If it doesn\'t exist yet, it\'s created the first time something is added';

  @override
  String get schemaEditFolderBlank =>
      'Blank means top level; if it doesn\'t exist yet, it\'s created the first time something is added';

  @override
  String get schemaEditAffectsNew =>
      'Only affects things added later; existing notes aren\'t moved.';

  @override
  String get schemaEditUpdateFromNet => 'Update from the web';

  @override
  String get schemaEditCurrencyCode => 'Currency code';

  @override
  String get schemaEditConvertTo => 'Convert to';

  @override
  String get schemaEditUpdateRate => 'Update exchange rate';

  @override
  String get schemaEditCustomKeepSpaces =>
      'Custom (leading and trailing spaces are kept)';

  @override
  String get schemaEditAffectsNewTimes =>
      'Only affects times written later; existing times aren\'t changed.';

  @override
  String get migrateCheckFailed =>
      'The schema was updated, but existing notes couldn\'t be checked';

  @override
  String get migrateFailed => 'Migration failed';

  @override
  String get migrateTitle =>
      'Bring existing notes up to date with the new schema?';

  @override
  String get migrateAffects => 'The schema change affects existing notes';

  @override
  String get migrateBody =>
      'The notes still use the old wording and the app won\'t recognize them unless changed. Change them to:';

  @override
  String get migrateOnlyLabels =>
      'Only the title or label text changes; the original is backed up first.';

  @override
  String get migrateManual => 'You need to handle these yourself:';

  @override
  String get commonLater => 'Later';

  @override
  String get commonGotIt => 'Got it';

  @override
  String get migrateAction => 'Migrate';

  @override
  String get timeTidyFailed => 'Couldn\'t tidy';

  @override
  String get timeTidyAskTitle => 'Tidy the times in existing itineraries?';

  @override
  String get timeTidyPreview => 'Preview and tidy';

  @override
  String homeExpenseToday(String amount) {
    return 'Today $amount';
  }

  @override
  String homeExpenseTrip(String amount) {
    return 'Trip total $amount';
  }

  @override
  String homeShoppingAllBought(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'All bought ($_temp0)';
  }

  @override
  String homeShoppingLeft(int left, int bought, int total) {
    return '$left left to buy, bought $bought/$total';
  }

  @override
  String todoDoneCount(int count) {
    return 'Done ($count)';
  }

  @override
  String homeTodoShowRecent(int count) {
    return 'Showing only the nearest $count';
  }

  @override
  String homeTodoMoreShowAll(int count) {
    return '$count more; show all';
  }

  @override
  String dayTimelineZoom(String level) {
    return 'Timeline: $level';
  }

  @override
  String editOverlapCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pairs of times overlap',
      one: '1 pair of times overlaps',
    );
    return '$_temp0';
  }

  @override
  String cantReadWithError(Object error) {
    return 'Can\'t read: $error';
  }

  @override
  String editDeleteWithChildren(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sub-items',
      one: '1 sub-item',
    );
    return 'Delete this item and its $_temp0?';
  }

  @override
  String shoppingBoughtOf(int bought, int total) {
    return 'Bought $bought/$total';
  }

  @override
  String todoMoveInCount(int count) {
    return 'Move in from other blocks ($count)';
  }

  @override
  String todoEnabledBackup(String backup) {
    return 'To-dos enabled; the original is backed up at $backup';
  }

  @override
  String dayDeleted(String title) {
    return 'Deleted \"$title\"';
  }

  @override
  String dayDeleteQuestion(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String dayDeleteLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'The $_temp0 below will be deleted too. This can\'t be undone.';
  }

  @override
  String itineraryDayCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0 of itinerary';
  }

  @override
  String dayAlreadyExists(String date) {
    return '$date already exists';
  }

  @override
  String wishSaveFailed(Object error) {
    return 'Couldn\'t save: $error';
  }

  @override
  String shoppingMoved(int count, String target, String backup) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Moved $_temp0 to $target; the original is backed up at $backup';
  }

  @override
  String todoMoved(int count, String backup) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to-dos',
      one: '1 to-do',
    );
    return 'Moved in $_temp0; the original is backed up at $backup';
  }

  @override
  String postponed(int count, int minutes, String suffix) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Postponed $_temp0 by $minutes minutes$suffix';
  }

  @override
  String movedTo(String to, String suffix) {
    return 'Moved to $to$suffix';
  }

  @override
  String movedCopyKept(String to, String from) {
    return 'Added to $to, but the one on $from wasn\'t removed, so both days have it now';
  }

  @override
  String wishCopyKept(String to, String from) {
    return 'Added to $to, but the one on $from wasn\'t removed, so both have it now';
  }

  @override
  String pickOneRemoved(String days, String suffix) {
    return 'Removed from $days$suffix';
  }

  @override
  String pickOneNoMatch(String mark) {
    return 'No other day has the same item marked \"$mark\"';
  }

  @override
  String shoppingBudgetAmount(String amount) {
    return 'Budget $amount';
  }

  @override
  String shoppingReceivableAmount(String amount) {
    return 'To collect $amount';
  }

  @override
  String shoppingCollectedAmount(String amount) {
    return 'Collected $amount';
  }

  @override
  String shoppingPaidAmount(String amount) {
    return 'Paid $amount';
  }

  @override
  String shoppingOpenPlace(String name) {
    return 'Open place: $name';
  }

  @override
  String settleTitle(String client) {
    return 'Settle up with $client';
  }

  @override
  String settleNotBought(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items aren\'t bought yet and are',
      one: '1 item isn\'t bought yet and is',
    );
    return '$_temp0 not included.';
  }

  @override
  String settleShareTitle(String client) {
    return 'Shopping for $client';
  }

  @override
  String settleMarkBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected items',
      one: '1 selected item',
    );
    return 'The $_temp0 will be marked \"已收款：是\" in the notes.';
  }

  @override
  String wishChangeFailed(Object error) {
    return 'Couldn\'t change: $error';
  }

  @override
  String wishAdded(String path) {
    return 'Added $path';
  }

  @override
  String wishScheduled(String title, String date) {
    return 'Scheduled \"$title\" on $date';
  }

  @override
  String wishPointCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places',
      one: '1 place',
    );
    return '$_temp0';
  }

  @override
  String wishScheduledOn(String dates) {
    return 'Scheduled $dates';
  }

  @override
  String placeAdded(String name) {
    return 'Added \"$name\"';
  }

  @override
  String cantSave(Object error) {
    return 'Couldn\'t save: $error';
  }

  @override
  String placeOpenUrlFailed(String url) {
    return 'Couldn\'t open the URL: $url';
  }

  @override
  String placeDeleteQuestion(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String placesNoCoordsCount(int count) {
    return 'No coordinates ($count)';
  }

  @override
  String placesTotalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places',
      one: '1 place',
    );
    return '$_temp0 in total';
  }

  @override
  String coordsSaved(String name) {
    return 'Coordinates written to \"$name\"';
  }

  @override
  String coordsSaveFailed(Object error) {
    return 'Couldn\'t write the coordinates: $error';
  }

  @override
  String shareFailed(Object error) {
    return 'Couldn\'t share: $error';
  }

  @override
  String folderReadFailed(Object error) {
    return 'Can\'t read the folder: $error';
  }

  @override
  String aiProvideCharCount(int count) {
    return '$count characters';
  }

  @override
  String aiProvideHideCodes(int count) {
    return 'Hide booking codes ($count)';
  }

  @override
  String aiProvideHideClients(int count) {
    return 'Hide clients ($count)';
  }

  @override
  String aiApplyWarned(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected changes have warnings',
      one: '1 selected change has a warning',
    );
    return '$_temp0; review before applying';
  }

  @override
  String aiApplyCount(int count) {
    return 'Apply $count';
  }

  @override
  String aiApplied(int count) {
    return 'Applied $count';
  }

  @override
  String aiRemovedCount(int count) {
    return 'Removed $count';
  }

  @override
  String aiRemovedTitle(String title) {
    return 'Removed \"$title\" from the list';
  }

  @override
  String aiUnchangedLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '…$_temp0 unchanged';
  }

  @override
  String aiNotWritten(Object error) {
    return 'Nothing was written: $error';
  }

  @override
  String exportPickDates(int picked, int total) {
    return 'Choose dates ($picked / $total)';
  }

  @override
  String exportPdfFailed(Object error) {
    return 'Couldn\'t create the PDF: $error';
  }

  @override
  String schemaUpdatedBackup(String backup) {
    return 'schema.yml updated; the original is backed up at $backup';
  }

  @override
  String schemaWriteFailed(Object error) {
    return 'Couldn\'t write schema.yml: $error';
  }

  @override
  String schemaRateLabel(String from, String to) {
    return '1 $from = how many $to';
  }

  @override
  String migrateWillChange(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
    );
    return 'These $_temp0 will change:';
  }

  @override
  String timeTidyNothing(String standard) {
    return 'No times need tidying: all are already $standard';
  }

  @override
  String timeTidyAskBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '$_temp0 in existing itineraries write the time differently from the standard format. Preview and tidy now? (You can skip this and tidy later from the editor.)';
  }

  @override
  String expenseAddKeyword(String keyword) {
    return 'Add $keyword';
  }

  @override
  String expenseTodayKeyword(String keyword) {
    return 'Today\'s $keyword';
  }

  @override
  String tripExpenseTotal(String keyword) {
    return 'Trip $keyword total';
  }

  @override
  String mapMissingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places have',
      one: '1 place has',
    );
    return '$_temp0 no coordinates';
  }

  @override
  String mapDayMap(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places',
      one: '1 place',
    );
    return 'Map for the day ($_temp0)';
  }

  @override
  String mapStopsRange(int from, int to) {
    return 'Stops $from–$to';
  }

  @override
  String mapTransitLegs(int count) {
    return 'View public transit leg by leg ($count)';
  }

  @override
  String nearbyTitle(int count) {
    return 'Also nearby ($count)';
  }

  @override
  String nearbyFrom(String name, String distance) {
    return '$distance from $name';
  }

  @override
  String plansItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String dayShoppingPassBy(int count) {
    return 'To buy along the way today ($count)';
  }

  @override
  String stayCheckIn(String when) {
    return 'Check-in $when';
  }

  @override
  String stayCheckOut(String when) {
    return 'Check-out $when';
  }

  @override
  String stayConfirmation(String code) {
    return 'Booking code $code';
  }

  @override
  String transportConfirmation(String code) {
    return 'Booking code $code';
  }

  @override
  String transportSeat(String seat) {
    return 'Seat $seat';
  }

  @override
  String transportLuggage(String luggage) {
    return 'Luggage $luggage';
  }

  @override
  String plansCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count plans',
      one: '1 plan',
    );
    return '$_temp0';
  }

  @override
  String planAdopted(String id) {
    return 'Plan $id adopted';
  }

  @override
  String timelinePlaceLabel(String name) {
    return 'Place: $name';
  }

  @override
  String newDayTitle(String date) {
    return 'Add $date';
  }

  @override
  String newDayAddTo(String title) {
    return 'Add to $title';
  }

  @override
  String pickOneTitle(String title) {
    return 'Pick this day: $title';
  }

  @override
  String summaryDetailLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'Notes: $_temp0';
  }

  @override
  String pickOneExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses, which are',
      one: '1 expense, which is',
    );
    return 'It has $_temp0 no longer counted in the trip total once removed';
  }

  @override
  String pickOneRemoveCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Remove $_temp0 from other days';
  }

  @override
  String placePickerLoadFailed(Object error) {
    return 'Couldn\'t load the places: $error';
  }

  @override
  String placePickerWholeArea(String name) {
    return 'Whole area: $name';
  }

  @override
  String postponeTitle(String date) {
    return 'Postpone $date';
  }

  @override
  String postponeMinutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String postponeLess(int minutes) {
    return '$minutes min less';
  }

  @override
  String postponeMore(int minutes) {
    return '$minutes min more';
  }

  @override
  String postponeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return 'Postpone $_temp0';
  }

  @override
  String shopEditSaveClient(String name) {
    return 'Save \"$name\" to the client list';
  }

  @override
  String shopMigrateInto(String target) {
    return 'Move into \"$target\"';
  }

  @override
  String moveInCount(int count) {
    return 'Move in ($count)';
  }

  @override
  String moveFrom(String title) {
    return 'From $title';
  }

  @override
  String todoMigrateInto(String heading) {
    return 'Move into \"$heading\"';
  }

  @override
  String todoWithChildren(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sub-items',
      one: '1 sub-item',
    );
    return 'Includes $_temp0';
  }

  @override
  String todoReminderAt(String when) {
    return 'Reminder: $when';
  }

  @override
  String todoDeleteWithChildren(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sub-items',
      one: '1 sub-item',
    );
    return 'Delete this to-do and its $_temp0?';
  }

  @override
  String wishReturnTitle(String title) {
    return 'Return to wishlist: $title';
  }

  @override
  String wishReturnExisting(String path) {
    return 'Already exists: $path';
  }

  @override
  String wishReturnNewFile(String path) {
    return 'Create new file: $path';
  }

  @override
  String wishReturnAppendNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'Append the notes to the end of the file ($_temp0)';
  }

  @override
  String wishReturnNotesDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'These $_temp0 will be deleted too (the original is backed up)';
  }

  @override
  String wishReturnExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses, which are',
      one: '1 expense, which is',
    );
    return 'It has $_temp0 no longer counted in the trip total once returned';
  }

  @override
  String wishScheduleTitle(String title) {
    return 'Schedule to a day: $title';
  }

  @override
  String moveDayTitle(String title) {
    return 'Move to another day: $title';
  }

  @override
  String moveDayKeepTime(String time) {
    return 'Keep time $time';
  }

  @override
  String summaryExpenseCount(int count) {
    return 'Expenses: $count';
  }

  @override
  String placeShoppingTitle(int count) {
    return 'Shopping to do here ($count)';
  }

  @override
  String placesCountShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places',
      one: '1 place',
    );
    return '$_temp0';
  }

  @override
  String mapPlaceN(int n) {
    return 'Place $n';
  }

  @override
  String wikiNoteNotFound(String name) {
    return 'Note not found: $name';
  }

  @override
  String wikiPlaceNotFound(String name) {
    return 'No place data found for \"$name\"';
  }

  @override
  String imageLoadFailed(String name) {
    return '$name (failed to load)';
  }

  @override
  String imageTapToLoad(String name, String host) {
    return '$name (tap to load from $host)';
  }

  @override
  String imageNotFound(String name) {
    return 'Image not found: $name';
  }

  @override
  String get imageOpenFull => 'View image';

  @override
  String imageViewerCount(int index, int total) {
    return '$index / $total';
  }

  @override
  String openFailed(String url) {
    return 'Couldn\'t open: $url';
  }

  @override
  String folderTripCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return 'Trip created with $_temp0';
  }

  @override
  String folderCreateFilesFailed(Object error) {
    return 'Couldn\'t create the files: $error';
  }

  @override
  String folderFilesCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return 'Created $_temp0';
  }

  @override
  String timeTidyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return 'Tidy ($_temp0)';
  }

  @override
  String dateWithWeekday(String date, String weekday) {
    return '$date ($weekday)';
  }

  @override
  String closedOn(String name, String weekday) {
    return '$name is closed on $weekday';
  }

  @override
  String stayCancelDeadline(String name) {
    return 'Stay cancellation deadline: $name';
  }

  @override
  String get notifyChannelDescription => 'Reminders for itinerary to-dos';

  @override
  String get widgetExpiredHeader => 'Itinerary out of date';

  @override
  String get widgetExpiredTitle => 'Open the app to refresh';

  @override
  String widgetTodayLabel(String date) {
    return 'Today $date';
  }

  @override
  String get widgetNothingPlanned => 'Nothing planned today';

  @override
  String get widgetNothingMore => 'Nothing more today';

  @override
  String get widgetNext => 'Next';

  @override
  String get widgetOngoing => 'Now';

  @override
  String errRateNotFound(String from, String to) {
    return 'Couldn\'t find the $from → $to exchange rate; check the currency codes';
  }

  @override
  String errRateBadStatus(int code) {
    return 'The exchange rate service returned an error ($code)';
  }

  @override
  String get errRateUnreadable =>
      'Couldn\'t understand the exchange rate service\'s response';

  @override
  String get errRateTimeout =>
      'The connection timed out; keeping the existing rate';

  @override
  String get errRateOffline =>
      'Couldn\'t reach the exchange rate service (maybe no network); keeping the existing rate';

  @override
  String get errRateUnreachable =>
      'Couldn\'t reach the exchange rate service; keeping the existing rate';

  @override
  String get errListNameRequired => 'The list name is required';

  @override
  String get errListNameChars =>
      'The list name can\'t contain \\ / : * ? \" < > | or line breaks';

  @override
  String errNoteExists(String title) {
    return 'A note named \"$title\" already exists';
  }

  @override
  String errNotPlaceSection(String heading) {
    return '\"$heading\" isn\'t a section for places';
  }

  @override
  String errSectionNotFound(String heading) {
    return 'Section \"$heading\" not found';
  }

  @override
  String get errUnfinishedSave =>
      'This file wasn\'t fully saved last time. Please try again';

  @override
  String errPrepareSave(String error) {
    return 'Couldn\'t prepare to save: $error';
  }

  @override
  String errNotUtf8(String error) {
    return 'Not a valid UTF-8 text file: $error';
  }

  @override
  String get errNotesHaveHeadings =>
      'The notes contain a day or place heading and would be taken for an itinerary or place list';

  @override
  String get errRatePositive =>
      'The exchange rate must be a number greater than 0';

  @override
  String get errTextControlChars =>
      'The text can\'t contain line breaks or control characters';

  @override
  String errSchemaReloadFailed(String error) {
    return 'The edited schema.yml can\'t be loaded: $error';
  }

  @override
  String errSchemaLoadFailed(String error) {
    return 'schema.yml can\'t be loaded: $error';
  }

  @override
  String get errNoSchemaFile => 'The trip folder has no schema.yml';

  @override
  String get errSchemaChangedElsewhere =>
      'schema.yml was changed by another program. Please check it and try again';

  @override
  String get errSchemaHasTodo => 'schema.yml already has a to-do section';

  @override
  String originalLabel(String value) {
    return 'Originally: $value';
  }

  @override
  String aiApplyNothingFound(String mark) {
    return 'No AI changes found.\nCopy everything from “$mark” to “$mark end”; copying the whole reply also works.';
  }

  @override
  String aiApplySemantic(String title) {
    return 'Apply $title';
  }

  @override
  String aiApplyNewList(String name) {
    return 'Create new list: $name';
  }

  @override
  String get commonNone => 'None';

  @override
  String get listSeparator => ', ';

  @override
  String aiApplyInterrupted(String error, String written, String remaining) {
    return 'Failed partway: $error\nWritten: $written\nNot written yet: $remaining';
  }

  @override
  String aiApplyBackupAt(String path) {
    return 'Originals backed up in $path';
  }

  @override
  String aiLinkUnknown(String value) {
    return 'Couldn\'t understand: $value';
  }

  @override
  String aiLinkMissing(String value) {
    return 'Not found: $value';
  }

  @override
  String get aiShareSubject => 'Trip data';

  @override
  String get exportShareSubject => 'Itinerary';

  @override
  String get errFileJustChanged =>
      'The file was just changed; please try again';

  @override
  String errWithReason(String what, String error) {
    return '$what: $error';
  }

  @override
  String get errStaleReloaded =>
      'This was just changed elsewhere and has been reloaded; please try again. If it still fails, edit it in Obsidian';

  @override
  String get errSectionNotEditable =>
      'This section can\'t be edited here because its content changed. Pull to refresh on the itinerary page, or edit it in Obsidian';

  @override
  String get errDayNotEditable =>
      'This day can\'t be edited here because its content changed. Pull to refresh on the itinerary page, or edit it in Obsidian';

  @override
  String get errPlaceNotEditable =>
      'This place can\'t be edited here because its content changed or it is shown from two merged entries. Refresh the list, or edit it in Obsidian';

  @override
  String get errNoDayDate =>
      'Day headings have no year, month and day fields, so the calendar and adding days are unavailable. Set day_item.roles.date in schema.yml';

  @override
  String editEmpty(String what) {
    return '$what has no content yet.\nTap “Add item” or “Link a place” to start.';
  }

  @override
  String get itemDeleteTitle => 'Delete this item?';

  @override
  String itemDeleteWithChildren(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Delete this item and its $n sub-items?',
      one: 'Delete this item and its sub-item?',
    );
    return '$_temp0';
  }

  @override
  String editNamed(String name) {
    return 'Edit $name';
  }

  @override
  String moreNamed(String name) {
    return 'More: $name';
  }

  @override
  String dayPageNamed(String name) {
    return 'Day page: $name';
  }

  @override
  String boughtOfFull(int bought, int total) {
    return 'Bought $bought/$total';
  }

  @override
  String get todoEnableMessage =>
      'Adds a “✅ 待辦事項” section to schema.yml in the trip folder (two lines only; nothing else changes). The original is backed up in .vault_trip/backups/ first.';

  @override
  String get timesUnsorted => 'Times are out of order';

  @override
  String timesOverlap(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n time overlaps',
      one: '1 time overlap',
    );
    return '$_temp0';
  }

  @override
  String get wishNameHint => 'Kawagoe day trip';

  @override
  String willSaveAs(String path) {
    return 'Saved as $path';
  }

  @override
  String pickOnePartly(String done, String left) {
    return 'Removed from $done, but still on $left; please try again';
  }

  @override
  String returnedToWishlist(String name) {
    return 'Returned to wishlist: $name';
  }

  @override
  String get errSaveFailed => 'Couldn\'t save';

  @override
  String get errRosterFailed => 'Couldn\'t save to the client list';

  @override
  String shoppingGroupMoney(String receivable, String collected) {
    return 'To collect $receivable　Collected $collected';
  }

  @override
  String get rateLatest => 'Latest';

  @override
  String settleRateFetched(String date) {
    return '$date rate, used only for this settlement';
  }

  @override
  String settleRateLabel(String from, String to) {
    return '1 $from = how many $to (blank: no conversion)';
  }

  @override
  String settleFixedFee(String unit) {
    return 'Fixed fee ($unit)';
  }

  @override
  String get phoneAlarmAdded =>
      'Sent to the phone\'s clock app; check the alarm there';

  @override
  String get phoneAlarmOutOfRange =>
      'Alarms can only be set within the next 24 hours';

  @override
  String get phoneAlarmUnavailable =>
      'No clock app that can set alarms was found';

  @override
  String wishNoFolder(String folder) {
    return 'There is no wishlist folder yet.\nAdd one now to create “$folder”,\nor choose an existing folder; each file is one wishlist trip.';
  }

  @override
  String wishFolderEmpty(String folder) {
    return '“$folder” has no wishlist trips.\nAdd one, or choose another folder.';
  }

  @override
  String placeSaved(String name) {
    return 'Saved “$name”';
  }

  @override
  String placeRenameTitle(String from, String to) {
    return 'Rename “$from” to “$to”?';
  }

  @override
  String placeRenameAsk(int files, int links) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links links',
      one: '1 link',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files notes',
      one: '1 note',
    );
    return 'This also updates $_temp0 in $_temp1; originals are backed up first.';
  }

  @override
  String get placeRenameConfirm => 'Rename and update links';

  @override
  String get placeRenameFailedTitle => 'Some links weren\'t updated';

  @override
  String placeRenameFailed(String paths) {
    return 'The place was renamed, but these notes couldn\'t be changed. Update their links yourself:\n$paths';
  }

  @override
  String errPlaceRenameTaken(String name) {
    return 'The list already has “$name”, so links couldn\'t tell them apart. Choose another name';
  }

  @override
  String get filterAll => 'All';

  @override
  String get filterReserved => 'Booked';

  @override
  String get filterUnreserved => 'Not booked';

  @override
  String get filterNoCoordinates => 'No coordinates';

  @override
  String budgetOf(String amount) {
    return 'Budget $amount';
  }

  @override
  String budgetTotal(String total, String reserved, String unreserved) {
    return 'Total budget $total (booked $reserved, not booked $unreserved)';
  }

  @override
  String missingCoordsIntro(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n places have no coordinates.',
      one: '1 place has no coordinates.',
    );
    return '$_temp0 Tap one and pick its position on the map; the coordinates are saved to the note.';
  }

  @override
  String get errNoLatLngField =>
      'This schema has no coordinates field, so coordinates can\'t be saved';

  @override
  String newTripRateOf(String date) {
    return '$date rate';
  }

  @override
  String get newTripAreasHint => '東京、箱根';

  @override
  String get newTripNameHint => 'Tokyo winter trip';

  @override
  String newTripFileNames(String first, String last, int n) {
    return '$first … $last ($n files)';
  }

  @override
  String get schemaEditIntro =>
      'Edits change only that value in schema.yml; comments and layout stay as they are. The original is backed up in .vault_trip/backups/ before saving.';

  @override
  String schemaEditTimeExample(String range) {
    return 'New time ranges are written as $range';
  }

  @override
  String schemaEditTidyBody(String separator) {
    return 'Standardizes to HH:mm (24-hour) with “$separator” for ranges. Preview and choose line by line; originals are backed up first';
  }

  @override
  String schemaEditRateValue(String rate) {
    return '$rate (fixed rate, approximate)';
  }

  @override
  String get fieldTypeText => 'Text';

  @override
  String get fieldTypeLink => 'Link';

  @override
  String get fieldTypeLatLng => 'Coordinates';

  @override
  String get fieldTypeNumber => 'Number';

  @override
  String get fieldTypeCheckbox => 'Checkbox';

  @override
  String get folderKindItinerary => 'Itineraries';

  @override
  String get folderKindPlaces => 'Place lists';

  @override
  String get folderKindWishlist => 'Wishlist';

  @override
  String schemaEditFolderTitle(String kind) {
    return 'Where to put new notes: $kind';
  }

  @override
  String schemaEditRateFetched(String date, String from, String to) {
    return 'Filled in the $date rate ($from → $to); it is written only after you tap “Save”';
  }

  @override
  String migrateUnreadable(String names) {
    return 'These notes couldn\'t be read and were not checked: $names';
  }

  @override
  String migrateFailedSuffix(int n, String error) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '; $n notes failed ($error)',
      one: '; 1 note failed ($error)',
    );
    return '$_temp0';
  }

  @override
  String migrateDone(int n, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Updated $n notes',
      one: 'Updated 1 note',
    );
    return '$_temp0; originals backed up in $path';
  }

  @override
  String renameSection(String from, String to) {
    return 'Section heading: $from → $to';
  }

  @override
  String renameField(String from, String to) {
    return 'Place field: $from → $to';
  }

  @override
  String migrateHeadings(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n headings',
      one: '1 heading',
    );
    return '$_temp0';
  }

  @override
  String migrateFields(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n field lines',
      one: '1 field line',
    );
    return '$_temp0';
  }

  @override
  String titleWithDetail(String title, String detail) {
    return '$title ($detail)';
  }

  @override
  String timeTidyStandard(String separator) {
    return 'HH:mm (24-hour) with “$separator” for ranges';
  }

  @override
  String timeTidyFailedSuffix(int n, String error) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '; $n itineraries failed ($error)',
      one: '; 1 itinerary failed ($error)',
    );
    return '$_temp0';
  }

  @override
  String timeTidyDone(int lines, int files, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      lines,
      locale: localeName,
      other: '$lines lines',
      one: '1 line',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files itineraries',
      one: '1 itinerary',
    );
    return 'Tidied $_temp0 in $_temp1; originals backed up in $path';
  }

  @override
  String viewerReadFailed(String error) {
    return 'Couldn\'t read the file:\n$error';
  }

  @override
  String expensePickDateFor(String keyword) {
    return 'Choose the date for this $keyword';
  }

  @override
  String get todoCurrent => 'In progress';

  @override
  String get todoUpcoming => 'Upcoming';

  @override
  String get todoUndated => 'No date';

  @override
  String get distanceUnder100 => 'Under 100 m';

  @override
  String distanceAboutM(int n) {
    return 'About $n m';
  }

  @override
  String distanceAboutKm(String n) {
    return 'About $n km';
  }

  @override
  String get planBackup => 'Backup';

  @override
  String stayCancelBy(String when) {
    return 'Cancel by $when';
  }

  @override
  String alternativesCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n backups',
      one: '1 backup',
    );
    return '$_temp0';
  }

  @override
  String leadMinutes(int n) {
    return '$n min before';
  }

  @override
  String leadHours(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n hours before',
      one: '1 hour before',
    );
    return '$_temp0';
  }

  @override
  String leadHoursMinutes(int h, int m) {
    return '$h hr $m min before';
  }

  @override
  String yearMonth(String year, String month) {
    return '$year/$month';
  }

  @override
  String moveCarried(String items) {
    return 'Also moves: $items';
  }

  @override
  String moveToDate(String date) {
    return 'Move to $date';
  }

  @override
  String pickOneKeep(String value) {
    return 'Keep: $value';
  }

  @override
  String minutesShort(int n) {
    return '$n min';
  }

  @override
  String overlapWith(String time, String title) {
    return '⚠ Overlaps $time $title';
  }

  @override
  String shopDeleteMessage(String name, String extra) {
    return '“$name” will be deleted from the note$extra.';
  }

  @override
  String get shopMigrateIntro =>
      'Choose the shopping items to move out of the itinerary notes. They are removed from their original place; content, status and sub-lines move unchanged. Originals are backed up in .vault_trip/backups/ first.';

  @override
  String labelValue(String label, String value) {
    return '$label: $value';
  }

  @override
  String clearNamed(String label) {
    return 'Clear $label';
  }

  @override
  String get todoMigrateIntro =>
      'Choose the checkbox items to move in from other sections. They are removed from their original place; checked state and dates stay the same. Originals are backed up in .vault_trip/backups/ first.';

  @override
  String todoMigrateDue(String date) {
    return 'Add a due date to undated items: $date';
  }

  @override
  String homeTimeNote(String time, String home) {
    return '$time (Taiwan $home)';
  }

  @override
  String overdueLabel(String date) {
    return '$date overdue';
  }

  @override
  String linkOpenFailed(String url) {
    return 'Couldn\'t open: $url';
  }

  @override
  String linkUnsupported(String url) {
    return 'Unsupported link: $url';
  }

  @override
  String get folderCreateSchemaAsk =>
      'The built-in schema is in use. Create a schema.yml in the folder so you can adjust it later? (No files are overwritten)';

  @override
  String folderCreateFailed(String error) {
    return 'Couldn\'t create the file: $error';
  }

  @override
  String folderRecognized(int itineraries, int places, int others) {
    return 'Recognized: itineraries $itineraries, place lists $places, other $others.';
  }

  @override
  String schemaStatusBroken(String error) {
    return 'schema.yml can\'t be used, so the built-in schema is in use (read-only; your file is not overwritten).\n$error';
  }

  @override
  String schemaStatusFolder(String version) {
    return 'Using schema.yml in the trip folder (version $version).';
  }

  @override
  String schemaMissingFields(String fields) {
    return 'The new built-in schema adds place fields: $fields. Your schema.yml does not have them yet; add them to use those features.';
  }

  @override
  String timeTidyIntro(String standard) {
    return 'Standardizes leading times to $standard. Only the time changes; other text stays the same. Originals are backed up in .vault_trip/backups/ first.';
  }

  @override
  String get zoomSmall => 'Small';

  @override
  String get zoomMedium => 'Medium';

  @override
  String get zoomLarge => 'Large';

  @override
  String dateThenTime(String date, String time) {
    return '$date $time';
  }

  @override
  String approxAmount(String amount) {
    return 'about $amount';
  }

  @override
  String get aiAgentTitle => 'Default AI';

  @override
  String get aiProvideDownloadFile => 'Download file';

  @override
  String aiProvideDownloaded(String name) {
    return 'Saved to Downloads: $name';
  }

  @override
  String aiProvideDownloadFailed(Object error) {
    return 'Couldn\'t save the file: $error';
  }

  @override
  String aiProvideOtherAgentNote(String agent) {
    return '$agent can\'t pick a conversation when sharing. To use the original conversation, copy and paste, or download the file and attach it.';
  }

  @override
  String get exportPdfDownload => 'Download PDF';

  @override
  String get aiTitleOverview => 'Trip overview';

  @override
  String get aiTitleShopping => 'Shopping';

  @override
  String get aiTitleStays => 'Stays';

  @override
  String aiTitlePlaces(String name) {
    return 'Places: $name';
  }

  @override
  String aiTitlePlacesUnscheduled(String name) {
    return 'Places: $name (unscheduled)';
  }

  @override
  String get aiTitlePlaceLists => 'Place lists';

  @override
  String aiMissingCode(String code) {
    return 'Code $code (it may have been renamed; share the overview again)';
  }

  @override
  String get shopPaidSum => 'Total paid (optional)';

  @override
  String get shopPaidSumHelp =>
      'For discounts or tax-free, copy the receipt. If set it wins; otherwise paid per item × quantity';

  @override
  String shoppingBudgetTotal(String amount) {
    return 'Total budget $amount';
  }

  @override
  String shoppingBudgetEach(String each, String total) {
    return 'Budget per item $each (total $total)';
  }

  @override
  String shoppingPaidEach(String each, String total) {
    return 'Paid per item $each (total $total)';
  }

  @override
  String shoppingPaidSumAmount(String amount) {
    return 'Total paid $amount';
  }

  @override
  String get shoppingRenameTitle => 'Rename shopping fields';

  @override
  String get shoppingRenameBody =>
      'Rename “預算：” and “實付：” on shopping items in old notes to “單項預算：” and “單項實付：”; amounts stay the same';

  @override
  String get shoppingRenameNothing => 'No shopping fields need renaming';

  @override
  String shoppingRenameAsk(int lines, int files) {
    String _temp0 = intl.Intl.pluralLogic(
      lines,
      locale: localeName,
      other: '$lines lines',
      one: '1 line',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files notes',
      one: '1 note',
    );
    return '$_temp0 in $_temp1 still use the old “預算：” and “實付：”. Rename them to “單項預算：” and “單項實付：”? Amounts stay the same, place budgets are untouched, and originals are backed up first.';
  }

  @override
  String get shoppingRenameConfirm => 'Rename';

  @override
  String get shoppingRenameFailed => 'Couldn\'t rename';

  @override
  String shoppingRenameFailedSuffix(int n, String error) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '; $n notes failed ($error)',
      one: '; 1 note failed ($error)',
    );
    return '$_temp0';
  }

  @override
  String shoppingRenameDone(int lines, int files, String path) {
    String _temp0 = intl.Intl.pluralLogic(
      lines,
      locale: localeName,
      other: '$lines lines',
      one: '1 line',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files notes',
      one: '1 note',
    );
    return 'Renamed $_temp0 in $_temp1; originals backed up in $path';
  }

  @override
  String get dayViewMap => 'Map';

  @override
  String get mapNotScheduled => 'Not on any day yet';

  @override
  String get mapPlaceDetails => 'Details';

  @override
  String get mapAddToDay => 'Add to this day';

  @override
  String dayMapStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
    );
    return '$_temp0';
  }

  @override
  String dayStatusBeforeFirst(String name, String time) {
    return 'Next: $name in $time';
  }

  @override
  String dayStatusAtStopNext(String here, String time, String name) {
    return 'At $here. $name at $time';
  }

  @override
  String dayStatusAtStop(String here) {
    return 'At $here';
  }

  @override
  String dayStatusFree(String name, String time) {
    return 'Free time. $name in $time';
  }

  @override
  String dayStatusHeading(String name, String time) {
    return 'Heading to $name, $time left';
  }

  @override
  String dayStatusRideSoon(String time, String item) {
    return 'In $time: $item';
  }

  @override
  String dayStatusRiding(String item, String time) {
    return '$item, arriving $time';
  }

  @override
  String dayStatusBusyNext(String item, String time, String name) {
    return '$item. $name at $time';
  }

  @override
  String dayStatusBusy(String item) {
    return '$item';
  }

  @override
  String dayStatusUpcoming(String item, String time) {
    return 'Next: $item in $time';
  }

  @override
  String get stayUnlinked =>
      'Not matched to a place list, so the map view leaves it out';

  @override
  String get stayLinkTitle => 'Turn this line into a place link?';

  @override
  String stayLinkSame(int count) {
    return '$count stays in this note are written the same way. All of them will change.';
  }

  @override
  String get stayLinkConfirm => 'Use link';

  @override
  String get dayStatusDone => 'Nothing left today';

  @override
  String dayStatusAtStopHotel(String here, String hotel) {
    return 'At $here, then back to $hotel';
  }

  @override
  String dayStatusDoneHotel(String hotel) {
    return 'Nothing left today. Staying at $hotel';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String durationHours(int hours) {
    return '$hours h';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }
}
