import 'package:flutter/widgets.dart';

class AppLocalizations {
  AppLocalizations(this.locale);
  final Locale locale;
  static const supportedLocales = [Locale('en'), Locale('hi')];
  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  bool get _hi => locale.languageCode == 'hi';
  String get home => _hi ? 'होम' : 'Home';
  String get customers => _hi ? 'ग्राहक' : 'Customers';
  String get schedule => _hi ? 'शेड्यूल' : 'Schedule';
  String get history => _hi ? 'इतिहास' : 'History';
  String get settings => _hi ? 'सेटिंग' : 'Settings';
  String get dashboardDescription => _hi ? 'आज की वॉक और आपके काम का सार यहाँ दिखेगा।' : 'Your daily walks and business summary will appear here.';
  String get customersDescription => _hi ? 'ग्राहक और उनके पेट की जानकारी यहाँ मैनेज करें।' : 'Manage customers and their pets here.';
  String get scheduleDescription => _hi ? 'सुबह और शाम की नियमित वॉक का शेड्यूल।' : 'Manage recurring morning and evening walks.';
  String get historyDescription => _hi ? 'पूरी हुई वॉक और उनकी रिपोर्ट यहाँ मिलेंगी।' : 'Completed walks and reports will appear here.';
  String get preferences => _hi ? 'ऐप की पसंद' : 'App preferences';
  String get language => _hi ? 'भाषा' : 'Language';
  String get languageHelp => _hi ? 'ऐप में दिखाई देने वाली भाषा चुनें।' : 'Choose the language used in the app.';
  String get followPhone => _hi ? 'फोन की भाषा के अनुसार' : 'Follow phone language';
  String get hindi => 'हिंदी';
  String get english => 'English';
  String get appearance => _hi ? 'दिखावट' : 'Appearance';
  String get appearanceHelp => _hi ? 'अपनी स्क्रीन के लिए थीम चुनें।' : 'Choose how the app looks.';
  String get system => _hi ? 'सिस्टम डिफॉल्ट' : 'System default';
  String get light => _hi ? 'लाइट मोड' : 'Light mode';
  String get dark => _hi ? 'डार्क मोड' : 'Dark mode';
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();
  @override
  bool isSupported(Locale locale) => ['en', 'hi'].contains(locale.languageCode);
  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);
  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
