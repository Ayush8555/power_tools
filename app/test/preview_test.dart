// Renders the main screens with sample data to PNGs (light, dark, Hindi) so the design can be
// checked without a backend:   flutter test test/preview_test.dart --update-goldens
// Output: test/goldens/*.png with the real fonts and the illustrations in supabase/seed-media.
// Tagged "preview": pixels differ a little from machine to machine, so the release build leaves these out.
@Tags(['preview'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ameen_app/core/data/api.dart';
import 'package:ameen_app/core/data/media.dart';
import 'package:ameen_app/core/data/models.dart';
import 'package:ameen_app/core/state/providers.dart';
import 'package:ameen_app/core/theme/screen_fit.dart';
import 'package:ameen_app/core/theme/theme.dart';
import 'package:ameen_app/core/theme/tokens.dart';
import 'package:ameen_app/core/widgets/shell.dart';
import 'package:ameen_app/core/widgets/motion.dart';
import 'package:ameen_app/core/widgets/graphics.dart';
import 'package:ameen_app/features/auth/auth_screens.dart';
import 'package:ameen_app/features/auth/splash.dart';
import 'package:ameen_app/features/bookings/bookings.dart';
import 'package:ameen_app/features/cart/cart.dart';
import 'package:ameen_app/features/home/home.dart';
import 'package:ameen_app/features/products/categories.dart';
import 'package:ameen_app/features/products/product_detail.dart';
import 'package:ameen_app/features/products/search.dart';
import 'package:ameen_app/features/profile/profile.dart';
import 'package:ameen_app/core/widgets/scenes.dart';
import 'package:ameen_app/core/widgets/basics.dart';
import 'package:ameen_app/l10n/app_localizations.dart';

final _media = Directory('../supabase/seed-media');

Map<String, dynamic> _p(String id, String code, String name, String img, num price,
        {bool stock = true, bool spares = false, int ctn = 10, String? hi}) =>
    {
      'id': id, 'code': code, 'name_en': name, 'name_hi': hi, 'subcategory_id': 's1', 'kind': 'machine', 'brand': 'Madina Pro',
      'pcs_per_ctn': ctn, 'min_qty': 1, 'qty_step': 1, 'my_price': price, 'mrp': null, 'in_stock': stock,
      'image_url': 'seed/$img.png', 'thumb_url': 'seed/$img.png', 'image_count': 1, 'has_spares': spares,
      'specs_en': 'Power: 650 W\nChuck: 13 mm\nSpeed: 0-2800 rpm\nForward and reverse', 'warranty_months': 6,
      'images': [{'url': 'seed/$img.png'}],
    };

final _products = [
  _p('p1', '00001', 'Drill Machine 13mm', 'drill', 400, spares: true, hi: 'ड्रिल मशीन 13 मिमी'),
  _p('p2', '00014', 'Angle Grinder 4" 850W', 'grinder', 1487, hi: 'एंगल ग्राइंडर 4"'),
  _p('p3', '00027', 'Marble Cutter 1350W', 'marble', 2490, hi: 'मार्बल कटर'),
  _p('p4', '00041', 'Rotary Hammer 26mm', 'hammer', 4320, stock: false),
  _p('p5', '00052', 'Cordless Impact Wrench 21V', 'impact', 5080),
  _p('p6', '00066', 'Electric Blower 650W', 'blower', 1218),
  _p('p7', '00078', 'Inverter Welding Machine 200A', 'welder', 6384),
  _p('p8', '00102', 'Brush Cutter 52cc Side Pack', 'brushcutter', 8753),
];
List<Product> get products => _products.map(Product.new).toList();

final _profile = Profile({
  'status': 'active', 'type': 'wholesale', 'owner_name': 'Hafiz Ahmed', 'firm_name': 'Al Noor Hardware', 'role': 'owner',
  'email': 'alnoor@example.com', 'phone': '9876543210', 'greeting': 'salam', 'customer_code': 1653, 'language': 'en',
});

final _cats = [
  {'id': 'c1', 'name': 'Power Tools', 'icon_url': 'seed/cat-power.png', 'subcategories': [
    {'id': 's1', 'name': 'Drill Machines', 'image_url': 'seed/drill.png', 'children': []},
    {'id': 's2', 'name': 'Angle Grinders', 'image_url': 'seed/grinder.png', 'children': []},
    {'id': 's3', 'name': 'Marble Cutters', 'image_url': 'seed/marble.png', 'children': []},
    {'id': 's4', 'name': 'Blowers', 'image_url': 'seed/blower.png', 'children': []},
    {'id': 's5', 'name': 'Rotary Hammers', 'image_url': 'seed/hammer.png', 'children': []},
    {'id': 's6', 'name': 'Heat Guns', 'image_url': 'seed/heatgun.png', 'children': []},
  ]},
  {'id': 'c2', 'name': 'Cordless Tools', 'icon_url': 'seed/cat-cordless.png', 'subcategories': []},
  {'id': 'c3', 'name': 'Welding Machines', 'icon_url': 'seed/cat-welding.png', 'subcategories': []},
  {'id': 'c4', 'name': 'Garden Tools', 'icon_url': 'seed/cat-garden.png', 'subcategories': []},
];

HomeFeed _feed(String lang) => HomeFeed({
      'profile': _profile.j,
      'settings': {'shop_name': 'Madina Power Tools', 'support_phone': '+910000000000', 'coupons_enabled': true, 'catalogue_margin_pct': 15},
      'banners': [],
      'slides': _products.take(4).toList(),
      'categories': _cats.map((c) => {...c}..remove('subcategories')).toList(),
      'catalogues': [{'id': 'k1', 'title': 'Power Tools', 'pdf_url': 'x.pdf'}, {'id': 'k2', 'title': 'Garden Tools', 'pdf_url': 'y.pdf'}],
      'sections': [
        {'key': 'new_arrivals', 'title': lang == 'hi' ? 'नए उत्पाद' : 'New Arrivals', 'products': _products.skip(2).take(5).toList()},
        {'key': 'trending', 'title': lang == 'hi' ? 'ट्रेंडिंग' : 'Trending', 'products': _products.take(5).toList()},
      ],
      'unread': 3, 'cart_count': 2, 'pending_count': 1,
    });

final _cartLines = [
  {'product_id': 'p1', 'qty': 10, 'item_note': 'Blue box only', 'code': '00001', 'name_en': 'Drill Machine 13mm', 'my_price': 400, 'line_total': 4000, 'in_stock': true, 'thumb_url': 'seed/drill.png', 'pcs_per_ctn': 10, 'min_qty': 1, 'qty_step': 1},
  {'product_id': 'p3', 'qty': 2, 'code': '00027', 'name_en': 'Marble Cutter 1350W', 'my_price': 2490, 'line_total': 4980, 'in_stock': true, 'thumb_url': 'seed/marble.png', 'pcs_per_ctn': 4, 'min_qty': 1, 'qty_step': 1},
];

Map<String, dynamic> _booking(String id, int no, String status, num total, String item, String img) => {
      'id': id, 'booking_no': no, 'status': status, 'total_amount': total, 'subtotal': total, 'special_discount_amt': 412,
      'extra_discount_amt': 0, 'coupon_discount_amt': 0, 'placed_at': '2026-12-16T07:29:00Z', 'customer_line': 'L-CR-AL NOOR HARDWARE(1653)',
      'item_count': 3, 'first_item': item, 'first_thumb': 'seed/$img.png', 'cart_note': 'Send by VRL transport, urgent',
      'items': [
        {'product_id': 'p1', 'code': '00001', 'name': 'Drill Machine 13mm', 'unit_price': 400, 'qty': 10, 'qty_dispatched': 6, 'line_total': 4000, 'thumb_url': 'seed/drill.png'},
        {'product_id': 'p3', 'code': '00027', 'name': 'Marble Cutter 1350W', 'unit_price': 2490, 'qty': 2, 'qty_dispatched': 2, 'line_total': 4980, 'thumb_url': 'seed/marble.png', 'item_note': 'With extra blade'},
      ],
      'timeline': [
        {'status': 'pending', 'at': '2026-12-16T07:29:00Z'},
        {'status': 'confirmed', 'at': '2026-12-16T09:10:00Z'},
        if (status == 'dispatched') {'status': 'packed', 'at': '2026-12-17T05:00:00Z'},
        if (status == 'dispatched') {'status': 'dispatched', 'at': '2026-12-17T10:00:00Z'},
      ],
      'dispatch': status == 'dispatched' ? {'transport': 'VRL Logistics', 'vehicle_no': 'TS 09 UB 4521', 'lr_no': '88213', 'remarks': 'Delivered to godown'} : null,
      'challans': status == 'dispatched' ? [{'id': 'ch1', 'challan_no': 'CH-2026-0001', 'date': '2026-12-17', 'net_amount': 8980}] : [],
      'customer': {},
    };

class FakeApi extends Api {
  FakeApi() : super(SupabaseClient('http://localhost:1', 'anon', authOptions: const AuthClientOptions(autoRefreshToken: false)));
  @override
  Future<List<Product>> subcategoryProducts(String sub, {String? q, int page = 0}) async => page == 0 ? products : [];
  @override
  Future<CartSummary> cartSummary({String? coupon}) async =>
      CartSummary({'items': 2, 'subtotal': 8980, 'saved': 472.5, 'coupon_discount': 0, 'total': 8980, 'min_order_value': 0});
  @override
  Future<List<CartLine>> cart() async => _cartLines.map(CartLine.new).toList();
  @override
  Future<List<Booking>> bookings({required bool open, int page = 0}) async => page > 0
      ? []
      : [
          Booking(_booking('b1', 5973, 'pending', 68272, 'Drill Machine 13mm', 'drill')),
          Booking(_booking('b2', 5902, 'confirmed', 96820, 'Inverter Welding Machine 200A', 'welder')),
          Booking(_booking('b3', 5893, 'dispatched', 302500, 'Brush Cutter 52cc Side Pack', 'brushcutter')),
        ];
  @override
  Future<Booking?> booking(String id) async => Booking(_booking(id, 5893, 'dispatched', 8980, 'Drill Machine 13mm', 'drill'));
  @override
  Future<Product?> detail(String id) async => Product(_products.firstWhere((p) => p['id'] == id));
  @override
  Future<Map<String, dynamic>> publicSettings({bool full = false}) async => {'support_phone': '+910000000000'};
  @override
  Future<List<PendingItem>> pending() async => [
        PendingItem({'id': 'q1', 'product_id': 'p1', 'pending_qty': 4, 'code': '00027', 'name_en': 'Marble Cutter 1350W', 'my_price': 2490,
            'in_stock': false, 'thumb_url': 'seed/marble.png', 'booking_no': 5902}),
        PendingItem({'id': 'q2', 'product_id': 'p2', 'pending_qty': 10, 'code': '00041', 'name_en': 'Rotary Hammer 26mm', 'my_price': 4320,
            'in_stock': true, 'thumb_url': 'seed/drill.png', 'booking_no': 5893}),
      ];
}

class _Profile extends ProfileNotifier {
  @override
  Future<Profile?> build() async => _profile;
}

class _WaitingProfile extends ProfileNotifier {
  @override
  Future<Profile?> build() async => Profile({..._profile.j, 'status': 'pending'});
}

class _Home extends HomeNotifier {
  @override
  Future<HomeFeed> build() async {
    reminderShown = true;
    return _feed(ref.watch(langProvider));
  }
}

/// The live shop today: no catalogue PDFs uploaded in the admin panel.
class _HomeNoPdfs extends HomeNotifier {
  @override
  Future<HomeFeed> build() async {
    reminderShown = true;
    final f = _feed(ref.watch(langProvider));
    return HomeFeed({...f.j, 'catalogues': <Map<String, dynamic>>[]});
  }
}

class _Cart extends CartNotifier {
  @override
  Future<List<CartLine>> build() async => _cartLines.map(CartLine.new).toList();
}

class _Count extends CountNotifier {
  _Count(this.v);
  final int v;
  @override
  int build() => v;
}

class _Locale extends LocaleNotifier {
  _Locale(this.l);
  final Locale l;
  @override
  Locale build() => l;
}

Future<void> _loadFonts() async {
  Future<void> fam(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  const d = 'assets/fonts';
  await fam('BigShoulders', ['$d/BigShouldersDisplay-Bold.ttf', '$d/BigShouldersDisplay-ExtraBold.ttf']);
  await fam('Plex', ['$d/IBMPlexSans-Regular.ttf', '$d/IBMPlexSans-Medium.ttf', '$d/IBMPlexSans-SemiBold.ttf', '$d/IBMPlexSans-Bold.ttf']);
  await fam('JetMono', ['$d/JetBrainsMono-Medium.ttf', '$d/JetBrainsMono-Bold.ttf']);
  await fam('Mukta', ['$d/Mukta-Regular.ttf', '$d/Mukta-Medium.ttf', '$d/Mukta-Bold.ttf', '$d/Mukta-ExtraBold.ttf']);
  await fam('Hand', ['$d/DancingScript-Bold.ttf']);
  await fam('HindGuntur', ['$d/HindGuntur-Regular.ttf', '$d/HindGuntur-Medium.ttf', '$d/HindGuntur-Bold.ttf']);
  // Lucide icon font from the package
  final cfg = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
  final pkg = (cfg['packages'] as List).firstWhere((p) => p['name'] == 'lucide_icons_flutter');
  final root = Uri.parse(pkg['rootUri'] as String).toFilePath();
  final base = root.startsWith('/') ? root : '.dart_tool/$root';
  final ttf = Directory('$base/assets').listSync(recursive: true).whereType<File>().firstWhere((f) => f.path.endsWith('.ttf'));
  await fam('packages/lucide_icons_flutter/Lucide', [ttf.path]);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    confettiSeed = 7;
    greetingClock = () => DateTime(2026, 12, 16, 10);
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '1.0.0', buildNumber: '1', buildSignature: '');
    Hive.init(Directory.systemTemp.createTempSync().path);
    prefs = await Hive.openBox('prefs');
    await prefs.put('asked_push', true);
    await _loadFonts();
    localMedia = (p) {
      final f = File('${_media.path}/${p.split('/').last}');
      return f.existsSync() ? FileImage(f) : null;
    };
  });

  Future<void> shoot(WidgetTester tester, String name, String location,
      {Brightness b = Brightness.light, Locale locale = const Locale('en'), int frames = 8, Size size = const Size(412, 892), double dpr = 2, String? file, bool noPdfs = false, bool waiting = false, Future<void> Function(WidgetTester t)? then}) async {
    // decode the product photos before any screen asks for them: a photo first asked for by a screen loads on the
    // test clock, and waiting for it on the real clock would never end
    await tester.runAsync(() async {
      await Future.wait(_media.listSync().whereType<File>().where((f) => f.path.endsWith('.png')).map((f) {
        final done = Completer<void>();
        final stream = FileImage(f).resolve(ImageConfiguration.empty);
        late final ImageStreamListener l;
        l = ImageStreamListener((_, _) {
          stream.removeListener(l);
          if (!done.isCompleted) done.complete();
        }, onError: (_, _) {
          if (!done.isCompleted) done.complete();
        });
        stream.addListener(l);
        return done.future;
      }));
    });
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: location, routes: [
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/waiting', builder: (_, _) => const WaitingScreen()),
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/signup', builder: (_, _) => const SignUpScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/products', builder: (_, _) => const CategoriesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/bookings', builder: (_, _) => const BookingsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/cart', builder: (_, _) => const CartScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/pending', builder: (_, _) => const PendingScreen())]),
        ],
      ),
      GoRoute(path: '/category/:id', builder: (_, s) => CategoryProductsScreen(categoryId: s.pathParameters['id']!)),
      GoRoute(path: '/product/:id', builder: (_, s) => ProductDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/booking/:id', builder: (_, s) => BookingDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(path: '/scenes', builder: (_, _) => const _Scenes()),
      GoRoute(path: '/otp', builder: (_, _) => const OtpScreen(email: 'madina.hardware.store.owner2026@example.com')),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiProvider.overrideWithValue(FakeApi()),
        profileProvider.overrideWith(waiting ? _WaitingProfile.new : _Profile.new),
        homeProvider.overrideWith(noPdfs ? _HomeNoPdfs.new : _Home.new),
        cartProvider.overrideWith(_Cart.new),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        authProvider.overrideWith((ref) => const Stream.empty()),
        categoryTreeProvider.overrideWith((ref) => Stream.value(_cats.map(CategoryNode.new).toList())),
        localeProvider.overrideWith(() => _Locale(locale)),
        cartCountProvider.overrideWith(() => _Count(2)),
        unreadProvider.overrideWith(() => _Count(3)),
      ],
      child: Builder(builder: (context) {
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          routerConfig: router,
          locale: locale,
          supportedLocales: appLocales,
          localizationsDelegates: const [S.delegate, GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate, GlobalWidgetsLocalizations.delegate],
          theme: buildTheme(b == Brightness.light ? AppColors.light : AppColors.dark, b, locale),
          builder: (context, child) => ScreenFit(child: child!),
        );
      }),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (then != null) await then(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(file ?? 'goldens/$name.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('sign in', (t) => shoot(t, 'signin', '/signin'));
  testWidgets('sign up', (t) => shoot(t, 'signup', '/signup'));
  testWidgets('home writing', (t) => shoot(t, 'home_writing', '/home', frames: 3));
  testWidgets('home light', (t) => shoot(t, 'home_light', '/home'));
  testWidgets('home dark', (t) => shoot(t, 'home_dark', '/home', b: Brightness.dark));
  testWidgets('home hindi', (t) => shoot(t, 'home_hi', '/home', locale: const Locale('hi')));
  testWidgets('categories', (t) => shoot(t, 'categories', '/products'));
  testWidgets('category products', (t) => shoot(t, 'category', '/category/c1'));
  testWidgets('category products dark', (t) => shoot(t, 'category_dark', '/category/c1', b: Brightness.dark));
  testWidgets('product', (t) => shoot(t, 'product', '/product/p1'));
  testWidgets('cart', (t) => shoot(t, 'cart', '/cart'));
  testWidgets('bookings', (t) => shoot(t, 'bookings', '/bookings'));
  testWidgets('booking detail', (t) => shoot(t, 'booking_detail', '/booking/b3'));

  // motion: the welcome being written, and the party poppers mid-flight
  testWidgets('splash writing', (t) => shoot(t, 'splash_writing', '/splash', frames: 4));
  testWidgets('splash written', (t) => shoot(t, 'splash_written', '/splash', frames: 7));
  Future<void> party(WidgetTester t, {bool big = true}) async {
    celebrate(t.element(find.byType(Scaffold).first), big: big);
    for (var i = 0; i < 7; i++) {
      await t.pump(const Duration(milliseconds: 110));
    }
  }

  testWidgets('confetti cart', (t) => shoot(t, 'confetti_cart', '/cart', then: party));
  testWidgets('confetti home dark', (t) => shoot(t, 'confetti_home_dark', '/home', b: Brightness.dark, then: party));
  testWidgets('add to cart pop', (t) => shoot(t, 'add_pop', '/category/c1', then: (t) async {
        popAt(t.element(find.byType(Scaffold).first), at: const Offset(330, 300));
        await t.pump(const Duration(milliseconds: 90));
        await t.pump(const Duration(milliseconds: 90));
      }));

  testWidgets('profile', (t) => shoot(t, 'profile', '/profile'));
  testWidgets('search idle', (t) => shoot(t, 'search', '/search'));
  testWidgets('scenes', (t) => shoot(t, 'scenes', '/scenes', frames: 5));
  testWidgets('scenes dark', (t) => shoot(t, 'scenes_dark', '/scenes', b: Brightness.dark, frames: 9));
  // every screen size: a Galaxy S23 (360 wide), a small phone, an S23 Ultra, a tablet upright and sideways
  testWidgets('home s23', (t) => shoot(t, 'size_s23_home', '/home', size: const Size(360, 780)));
  testWidgets('home small phone', (t) => shoot(t, 'size_small_home', '/home', size: const Size(320, 640)));
  testWidgets('home s23 ultra dark', (t) => shoot(t, 'size_ultra_home_dark', '/home', b: Brightness.dark, size: const Size(384, 824)));
  testWidgets('categories small phone', (t) => shoot(t, 'size_small_categories', '/products', size: const Size(320, 640)));
  testWidgets('home tablet', (t) => shoot(t, 'size_tablet_home', '/home', size: const Size(800, 1280)));
  testWidgets('home tablet sideways', (t) => shoot(t, 'size_tablet_wide_home', '/home', size: const Size(1280, 800)));
  testWidgets('categories tablet', (t) => shoot(t, 'size_tablet_categories', '/products', size: const Size(800, 1280)));
  testWidgets('product tablet', (t) => shoot(t, 'size_tablet_product', '/product/p1', size: const Size(800, 1280)));
  testWidgets('catalogues per category', (t) => shoot(t, 'catalogues_dark', '/home', b: Brightness.dark, noPdfs: true, then: (t) async {
        await t.drag(find.byType(CustomScrollView), const Offset(0, -330));
        await t.pump(const Duration(milliseconds: 300));
      }));
  // Play Store phone screenshots, 1080 × 1920: flutter test test/preview_test.dart --plain-name store --update-goldens
  Future<void> store(WidgetTester t, String file, String location, {int frames = 8}) => shoot(t, file, location,
      size: const Size(360, 640), dpr: 3, frames: frames, file: '../../store/play/graphics/$file.png');
  testWidgets('store 1 home', (t) => store(t, 'phone_01_home', '/home'));
  testWidgets('store 2 categories', (t) => store(t, 'phone_02_categories', '/products'));
  testWidgets('store 3 product', (t) => store(t, 'phone_03_product', '/product/p1'));
  testWidgets('store 4 products', (t) => store(t, 'phone_04_products', '/category/c1'));
  testWidgets('store 5 booking', (t) => store(t, 'phone_05_booking', '/booking/b3'));
  testWidgets('store 6 pending', (t) => store(t, 'phone_06_pending', '/pending'));
  testWidgets('store 7 profile', (t) => store(t, 'phone_07_profile', '/profile'));
  testWidgets('store 8 sign in', (t) => store(t, 'phone_08_signin', '/signin', frames: 12));
  testWidgets('waiting, can delete', (t) => shoot(t, 'waiting', '/waiting', waiting: true, size: const Size(360, 780), frames: 12,
      then: (t) async {
        await t.drag(find.byType(ListView), const Offset(0, -600));
        await t.pump(const Duration(milliseconds: 400));
      }));
  testWidgets('otp long email', (t) => shoot(t, 'otp', '/otp', b: Brightness.dark));
  Future<void> menu(WidgetTester t) async {
    shellScaffoldKey.currentState!.openDrawer();
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('menu over the bar', (t) => shoot(t, 'menu_dark', '/home', b: Brightness.dark, then: menu));
  testWidgets('menu light', (t) => shoot(t, 'menu_light', '/home', then: menu));
  testWidgets('fly to cart', (t) => shoot(t, 'fly', '/category/c1', then: (t) async {
        flyToCart(t.element(find.byType(Scaffold).first), child: const TileImage('seed/drill.png', radius: 0), from: const Offset(330, 300));
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 300));
      }));
}

class _Scenes extends StatelessWidget {
  const _Scenes();
  @override
  Widget build(BuildContext context) {
    final all = <(String, Widget)>[
      ('cart', Scene.cart()), ('search', Scene.search()), ('clock', Scene.clock()), ('offline', Scene.offline()),
      ('bell', Scene.bell()), ('box', Scene.box()), ('truck', Scene.truck()), ('gears', Scene.gears()),
      ('rocket', Scene.rocket()), ('trophy', Scene.trophy()), ('clipboard', Scene.clipboard()), ('packing', Scene.packing()),
      ('cancelled', Scene.cancelled()),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const StatusBanner(status: 'dispatched', no: 5893),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.count(crossAxisCount: 3, childAspectRatio: 1.2, padding: const EdgeInsets.all(6), children: [
              for (final (_, w) in all) w,
            ]),
          ),
        ]),
      ),
    );
  }
}
