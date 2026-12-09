class AppConstants {
  AppConstants._();

  static const String appName = 'KhetKhata';
  static const String tagline = 'हर खेत का हिसाब, हर रुपये का रिकॉर्ड।';
  static const String packageId = 'com.khetkhata.app';
  static const int backupFormatVersion = 3;
  static const int databaseSchemaVersion = 3;

  static const List<Map<String, String>> defaultExpenseCategories = [
    {'name': 'Ploughing (जुताई)', 'icon': 'agriculture'},
    {'name': 'Sowing (बुवाई)', 'icon': 'grass'},
    {'name': 'Field Prep / Sugarcane', 'icon': 'landscape'},
    {'name': 'Seeds (बीज)', 'icon': 'spa'},
    {'name': 'Fertilizers (खाद)', 'icon': 'science'},
    {'name': 'Pesticides & Medicine', 'icon': 'medical_services'},
    {'name': 'Irrigation & Water', 'icon': 'water_drop'},
    {'name': 'Labour & Wages', 'icon': 'groups'},
    {'name': 'Harvesting (कटाई)', 'icon': 'content_cut'},
    {'name': 'Transportation', 'icon': 'local_shipping'},
    {'name': 'Other Expenses', 'icon': 'receipt_long'},
  ];

  static const List<String> moneyOutCategories = [
    'Household Expenses',
    'Personal Expenses',
    'General Expenses',
    'Machinery & Repair',
    'Other Payments',
  ];

  static const List<String> moneyInSources = [
    'Crop Sale',
    'Other Farm Income',
    'Other Income',
    'Money Received',
  ];
}
