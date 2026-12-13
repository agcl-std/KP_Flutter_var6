import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase/supabase.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'core/app_config.dart';
import 'core/auth/auth_repository.dart';
import 'core/state/auth_provider.dart';
import 'core/repositories/catalog_repositories.dart';
import 'core/state/catalog_provider.dart';
import 'core/state/profile_provider.dart';
import 'core/state/settings_provider.dart';
import 'core/storage/local_store.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/home/app_shell.dart';
import 'firebase_options.dart';

// DSN Sentry передається через --dart-define=SENTRY_DSN=...; без нього Sentry вимкнено.
const _sentryDsn = String.fromEnvironment('SENTRY_DSN');
// Publishable-ключ Supabase публічний за задумом: доступ обмежують політики RLS.
const _supabaseUrl = 'https://ttgprlcmlyhbxkjjzvwr.supabase.co';
const _supabaseKey = 'sb_publishable_wEt342HdjAksTbFd6OVwUw_sc-k3T8O';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final store = await LocalStore.open();
  final db = SupabaseClient(_supabaseUrl, _supabaseKey);
  await SentryFlutter.init(
    (o) => o.dsn = _sentryDsn,
    appRunner: () => runApp(MyApp(store: store, db: db)),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.store, required this.db});

  final LocalStore store;
  final SupabaseClient db;

  @override
  Widget build(BuildContext context) {
    final repo = AuthRepository();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider(store)),
        ChangeNotifierProvider(create: (_) => AuthProvider(repo)),
        ChangeNotifierProvider(create: (_) => ProfileProvider(repo, store)),
        Provider<DisciplinesRepository>(create: (_) => SupabaseDisciplinesRepository(db)),
        Provider<MaterialsRepository>(create: (_) => SupabaseMaterialsRepository(db)),
        Provider<FileStorageRepository>(create: (_) => SupabaseFileStorageRepository(db)),
        // Каталог слідкує за користувачем: після входу підписується на його таблиці Supabase.
        ChangeNotifierProxyProvider<AuthProvider, CatalogProvider>(
          create: (c) => CatalogProvider(c.read(), c.read(), c.read()),
          update: (_, auth, catalog) => catalog!..bindUser(auth.user?.uid),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          // Відновлення сеансу: Firebase зберігає користувача між запусками.
          // У dev-збірці в кутку показується банер DEV.
          builder: (context, child) => AppConfig.isDev
              ? Banner(message: 'DEV', location: BannerLocation.topEnd, child: child!)
              : child!,
          home: Consumer<AuthProvider>(
            builder: (context, auth, _) {
              if (!auth.ready) {
                return const Scaffold(body: Center(child: CircularProgressIndicator()));
              }
              return auth.user == null ? const LoginScreen() : const AppShell();
            },
          ),
        ),
      ),
    );
  }
}
