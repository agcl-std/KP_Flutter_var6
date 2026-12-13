/// Конфігурація середовища; значення передаються через --dart-define-from-file=env/<env>.json.
class AppConfig {
  static const env = String.fromEnvironment('APP_ENV', defaultValue: 'prod');
  static const appName = String.fromEnvironment('APP_NAME', defaultValue: 'Каталог навчальних матеріалів');
  static bool get isDev => env == 'dev';
}
