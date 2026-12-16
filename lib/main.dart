import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'core/config/app_config.dart';
import 'core/models/package_model.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/packages_provider.dart';
import 'shared/theme/app_theme.dart';

import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/register_screen.dart';
import 'features/auth/screens/forgot_password_screen.dart';
import 'features/home/screens/home_screen.dart';
import 'features/packages/screens/country_picker_screen.dart';
import 'features/packages/screens/packages_screen.dart';
import 'features/packages/screens/package_detail_screen.dart';
import 'features/checkout/screens/checkout_screen.dart';
import 'features/my_esims/screens/my_esims_screen.dart';
import 'features/esim_check/screens/esim_check_screen.dart';
import 'features/profile/screens/profile_screen.dart';
import 'features/orders/screens/order_track_screen.dart';
import 'features/system/update_required_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load(); // pengaturan dari dashboard (maks 4 detik, gagal = pakai bawaan)
  usePathUrlStrategy(); // URL bersih di web (tanpa #); tidak berpengaruh di aplikasi HP
  runApp(const GohoSimApp());
}

// â”€â”€ Router â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
final _router = GoRouter(
  initialLocation: '/home',
  redirect: (context, state) {
    final auth = context.read<AuthProvider>();
    final loc  = state.uri.toString();

    // Alamat root dengan tambahan query (mis. dari Instagram/iklan: /?utm_source=...&fbclid=...)
    // tidak punya rute sendiri → arahkan ke beranda.
    if (state.uri.path == '/' || state.uri.path.isEmpty) return '/home';

    // Masih loading â†’ tunggu (tidak redirect)
    if (auth.state == AuthState.unknown) return null;

    final loggedIn = auth.state == AuthState.authenticated;

    // Halaman terlindung â€” harus login
    final protected = ['/my-esims', '/profile']; // /checkout terbuka untuk tamu (tanpa akun)
    final needsAuth = protected.any((p) => loc.startsWith(p));
    if (needsAuth && !loggedIn) return '/login?from=${Uri.encodeComponent(loc)}';

    // Sudah login, jangan balik ke login/register
    if (loggedIn && (loc == '/login' || loc == '/register')) return '/home';

    return null;
  },
  routes: [
    // Rute root eksplisit: /?utm_source=...&fbclid=... (link IG/iklan) langsung ke beranda
    GoRoute(path: '/', redirect: (_, __) => '/home'),
    GoRoute(path: '/login',           builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/register',        builder: (_, __) => const RegisterScreen()),
    GoRoute(path: '/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
    GoRoute(path: '/home',     builder: (_, __) => const HomeScreen()),
    GoRoute(path: '/my-esims',    builder: (_, __) => const MyEsimsScreen()),
    GoRoute(path: '/esim-check', builder: (_, __) => const EsimCheckScreen()),
    GoRoute(path: '/profile',  builder: (_, __) => const ProfileScreen()),

    // Halaman pesanan tanpa login: /pesanan?c=CART-XXXX&k=KUNCI
    GoRoute(
      path: '/pesanan',
      builder: (_, state) => OrderTrackScreen(
        cart: state.uri.queryParameters['c'] ?? '',
        accessKey: state.uri.queryParameters['k'] ?? '',
      ),
    ),

    // Pilih negara (opsional: preselect dari query param)
    GoRoute(
      path: '/packages',
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return CountryPickerScreen(
          preselectedCode: state.uri.queryParameters['country'],
          preselectedName: state.uri.queryParameters['name'],
          topupMode: extra?['topupMode'] == true,
          topupOrderRef: extra?['topupOrderRef'] as String?,
          topupSupplier: extra?['topupSupplier'] as String?,
        );
      },
    ),

    // Daftar paket per negara
    GoRoute(
      path: '/packages/:code',
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>?;
        return PackagesScreen(
          countryCode: state.pathParameters['code']!,
          countryName: state.uri.queryParameters['name'] ?? state.pathParameters['code']!,
          topupMode: extra?['topupMode'] == true,
          topupOrderRef: extra?['topupOrderRef'] as String?,
          topupSupplier: extra?['topupSupplier'] as String?,
        );
      },
    ),

    // Package detail — tidak perlu login
    GoRoute(
      path: '/package-detail',
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final pkg   = extra?['package'] as EsimPackage?;
        final name  = extra?['countryName'] as String? ?? '';
        if (pkg == null) return const HomeScreen();
        return PackageDetailScreen(pkg: pkg, countryName: name);
      },
    ),

    // Checkout — package & countryName dikirim via extra
    GoRoute(
      path: '/checkout',
      builder: (_, state) {
        final extra = state.extra as Map<String, dynamic>?;
        final pkg   = extra?['package'] as EsimPackage?;
        final name  = extra?['countryName'] as String? ?? '';
        if (pkg == null) return const HomeScreen(); // fallback
        return CheckoutScreen(package: pkg, countryName: name);
      },
    ),
  ],
);

// â”€â”€ App root â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class GohoSimApp extends StatelessWidget {
  const GohoSimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..init()),
        ChangeNotifierProvider(create: (_) => PackagesProvider()),
      ],
      child: MaterialApp.router(
        title: 'GohoSIM',
        theme: AppTheme.light,
        routerConfig: _router,
        debugShowCheckedModeBanner: false,
        // Di web dengan layar lebar (PC), isi toko dibatasi selebar HP dan diletakkan di tengah.
        builder: (context, child) {
          if (AppConfig.updateRequired) return const UpdateRequiredScreen();
          final mq = MediaQuery.of(context);
          if (!kIsWeb || mq.size.width <= 600 || child == null) return child ?? const SizedBox.shrink();
          const w = 480.0;
          return ColoredBox(
            color: const Color(0xFFE6ECEF),
            child: Center(
              child: SizedBox(
                width: w,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24)],
                  ),
                  child: ClipRect(
                    child: MediaQuery(
                      data: mq.copyWith(size: Size(w, mq.size.height)),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
