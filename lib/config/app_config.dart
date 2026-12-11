/// App environment configuration.
/// Environment is selected at build time via --dart-define=ENV=<env>
class AppConfig {
  static const String env = String.fromEnvironment('ENV', defaultValue: 'dev');

  static String get baseUrl {
    switch (env) {
      case 'prod':
        return 'https://hradmin.hrlzone.com';
      case 'staging':
        return 'https://chat-backend-staging.up.railway.app';
      case 'dev':
      default:
        return 'https://betunnel.worldstories.net';
    }
  }

  static String get wsBaseUrl {
    switch (env) {
      case 'prod':
        return 'wss://hradmin.hrlzone.com';
      case 'staging':
        return 'wss://chat-backend-staging.up.railway.app';
      case 'dev':
      default:
        return 'wss://betunnel.worldstories.net';
    }
  }

  /// The website's OAuth client ID (public). The backend only accepts Google
  /// tokens issued for it.
  static const String googleWebClientId =
      '178215873544-vkekqui66hct1i12lpv26vg2babi1nf6.apps.googleusercontent.com';

  static String get envLabel => env.toUpperCase();
  static bool get isDev => env == 'dev';
  static bool get isStaging => env == 'staging';
  static bool get isProd => env == 'prod';
}
