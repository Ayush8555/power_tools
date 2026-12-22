import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Every call the app makes. Prices come only from v_catalogue / RPCs (PRD 8.2).
class Api {
  Api(this.db);
  final SupabaseClient db;

  static const pageSize = 20;

  /// Server language codes: en, hi, te, hi-Latn.
  static String serverLang(String appLang) => appLang == 'hi_Latn' ? 'hi-Latn' : appLang;

  // ---------------------------------------------------------------- profile
  Future<Profile?> profile() async {
    final r = await db.rpc('my_profile');
    return r == null ? null : Profile(Map<String, dynamic>.from(r as Map));
  }

  Future<Profile?> touchLogin(String appVersion, String? device) async {
    final r = await db.rpc('touch_login', params: {'p_app_version': appVersion, 'p_device_model': device});
    return r == null ? null : Profile(Map<String, dynamic>.from(r as Map));
  }

  /// Shop settings. [full] adds the long policy texts (privacy, terms, about us), which only the policy pages need:
  /// leaving them out keeps every app open small on a slow line.
  Future<Map<String, dynamic>> publicSettings({bool full = false}) async =>
      Map<String, dynamic>.from((await db.rpc('public_settings', params: {'p_full': full})) as Map? ?? {});

  Future<void> updateSettings({String? language, String? photoUrl, bool? offersPush}) =>
      db.rpc('update_my_settings', params: {'p_language': language, 'p_photo_url': photoUrl, 'p_offers_push': offersPush});

  Future<void> requestProfileChange(Map<String, dynamic> changes) => db.rpc('request_profile_change', params: {'p_changes': changes});
  Future<void> applyWholesale(String firm, String gstin, String address, String? shopPhoto) => db.rpc('apply_wholesale',
      params: {'p_firm': firm, 'p_gstin': gstin, 'p_address': address, 'p_shop_photo': shopPhoto});
  Future<void> setShopPhoto(String path) => db.rpc('set_my_shop_photo', params: {'p_path': path});

  /// Uploads a picked photo to `customer/<uid>/<name>` and returns the storage path.
  Future<String> uploadCustomerPhoto(List<int> bytes, String name) async {
    final uid = db.auth.currentUser!.id;
    final path = '$uid/$name';
    await db.storage.from('customer').uploadBinary(path, Uint8List.fromList(bytes),
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
    return path;
  }

  /// Signed link for a dispatch document or challan PDF of the caller's own booking.
  Future<String?> documentUrl(String bookingId, String path) async {
    final r = await db.functions.invoke('doc-url', body: {'booking_id': bookingId, 'path': path});
    return (r.data as Map?)?['url'] as String?;
  }

  Future<void> requestDeletion() => db.rpc('request_account_deletion');
  Future<void> registerDevice(String token, String platform, String version, String? model) => db.rpc('register_device',
      params: {'p_token': token, 'p_platform': platform, 'p_app_version': version, 'p_device_model': model});
  Future<void> unregisterDevice(String token) => db.rpc('unregister_device', params: {'p_token': token});

  // ---------------------------------------------------------------- home & catalogue
  Future<HomeFeed> homeFeed(String lang, {bool withReminder = true}) async => HomeFeed(Map<String, dynamic>.from(
      (await db.rpc('home_feed', params: {'p_lang': serverLang(lang), 'p_with_reminder': withReminder})) as Map));

  Future<List<CategoryNode>> categoryTree(String lang) async =>
      ((await db.rpc('category_tree', params: {'p_lang': serverLang(lang)})) as List).map((e) => CategoryNode(e as Map<String, dynamic>)).toList();

  List<Product> _products(dynamic r) {
    final l = (r as List).map((e) => Product(Map<String, dynamic>.from(e as Map))).toList();
    Product.remember(l);
    return l;
  }

  Future<List<Product>> subcategoryProducts(String sub, {String? q, int page = 0}) async => _products(await db.rpc(
      'subcategory_products', params: {'p_sub': sub, 'q': q, 'lim': pageSize, 'off': page * pageSize}));

  Future<List<Product>> search(String q, {int page = 0}) async =>
      _products(await db.rpc('search_products', params: {'q': q, 'lim': pageSize, 'off': page * pageSize}));

  Future<List<Product>> section(String key, {int page = 0}) async =>
      _products(await db.rpc('section_products', params: {'p_key': key, 'lim': pageSize, 'off': page * pageSize}));

  Future<List<Product>> spares(String machineId) async => _products(await db.rpc('spares_of', params: {'p_machine': machineId}));

  Future<List<Product>> byIds(List<String> ids) async => _products(await db.from('v_catalogue').select().inFilter('id', ids));

  Future<Product?> detail(String id) async {
    final r = await db.rpc('product_detail', params: {'p_id': id});
    if (r == null) return null;
    final p = Product(Map<String, dynamic>.from(r as Map));
    Product.remember([p]);
    return p;
  }

  Future<Product?> byCode(String code) async {
    final r = await db.rpc('product_by_code', params: {'p_code': code});
    return r == null ? null : Product(Map<String, dynamic>.from(r as Map));
  }

  Future<void> notifyMe(String productId) => db.rpc('notify_me', params: {'p_product': productId});

  /// Products the signed-in customer asked to be told about (open alerts).
  Future<Set<String>> myStockAlerts() async =>
      ((await db.rpc('my_stock_alerts')) as List? ?? const []).map((e) => '$e').toSet();

  // ---------------------------------------------------------------- cart & booking
  Future<List<CartLine>> cart() async =>
      ((await db.from('v_cart').select().order('created_at')) as List).map((e) => CartLine(Map<String, dynamic>.from(e))).toList();

  Future<int> cartSet(String productId, int qty, {String? note}) async =>
      (await db.rpc('cart_set', params: {'p_product': productId, 'p_qty': qty, 'p_note': note})) as int;

  Future<void> cartNote(String productId, String note) => db.rpc('cart_set_note', params: {'p_product': productId, 'p_note': note});

  Future<CartSummary> cartSummary({String? coupon}) async =>
      CartSummary(Map<String, dynamic>.from((await db.rpc('cart_summary', params: {'p_coupon': coupon})) as Map));

  Future<Map<String, dynamic>> placeBooking(String? note, String? coupon) async {
    final r = Map<String, dynamic>.from((await db.rpc('place_booking', params: {'p_note': note, 'p_coupon': coupon})) as Map);
    // a wrong coupon code comes back as {"error": "coupon_invalid"} (so the server can count it)
    if (r['error'] != null) throw PostgrestException(message: r['error'].toString());
    return r;
  }

  Future<List<Booking>> bookings({required bool open, int page = 0}) async {
    var q = db.from('v_my_bookings').select();
    q = open ? q.not('status', 'in', '("completed","cancelled")') : q.inFilter('status', ['completed', 'cancelled']);
    final r = await q.order('placed_at', ascending: false).range(page * pageSize, page * pageSize + pageSize - 1);
    return (r as List).map((e) => Booking(Map<String, dynamic>.from(e))).toList();
  }

  /// The caller's newest booking placed in the last few minutes, if any.
  Future<Booking?> latestBooking({Duration within = const Duration(minutes: 5)}) async {
    final since = DateTime.now().toUtc().subtract(within).toIso8601String();
    final r = await db.from('v_my_bookings').select().gte('placed_at', since).order('placed_at', ascending: false).limit(1);
    final l = r as List;
    return l.isEmpty ? null : Booking(Map<String, dynamic>.from(l.first as Map));
  }

  Future<Booking?> booking(String id) async {
    final r = await db.rpc('booking_detail', params: {'p_id': id});
    return r == null ? null : Booking(Map<String, dynamic>.from(r as Map));
  }

  Future<void> cancelBooking(String id, String? reason) => db.rpc('cancel_my_booking', params: {'p_id': id, 'p_reason': reason});

  Future<List<PendingItem>> pending() async =>
      ((await db.from('v_my_pending').select().order('created_at', ascending: false)) as List)
          .map((e) => PendingItem(Map<String, dynamic>.from(e))).toList();

  Future<void> removePending(String id) => db.rpc('remove_my_pending', params: {'p_id': id});

  // ---------------------------------------------------------------- notifications & reminders
  Future<List<AppNotification>> notifications(String lang, {int page = 0}) async => ((await db.rpc('my_notifications',
          params: {'p_lang': serverLang(lang), 'lim': 30, 'off': page * 30})) as List)
      .map((e) => AppNotification(Map<String, dynamic>.from(e as Map))).toList();

  Future<int> unreadCount() async => (await db.rpc('my_unread_count')) as int;
  Future<void> markRead([List<String>? ids]) => db.rpc('mark_notifications_read', params: {'p_ids': ids});
  Future<void> dismissReminder(String id, {bool clicked = false}) =>
      db.rpc('dismiss_reminder', params: {'p_id': id, 'p_clicked': clicked});

  // ---------------------------------------------------------------- help & staff
  Future<void> createTicket(String subject, String message) =>
      db.rpc('create_ticket', params: {'p_subject': subject, 'p_message': message});

  Future<List<Map<String, dynamic>>> myTickets() async =>
      ((await db.from('support_tickets').select().order('created_at', ascending: false)) as List).cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> staff() async => ((await db.rpc('my_staff')) as List).cast<Map<String, dynamic>>();
  Future<void> setStaffActive(String id, bool active) => db.rpc('set_staff_active', params: {'p_id': id, 'p_active': active});
  Future<void> inviteStaff(String name, String phone, String email) async {
    final r = await db.functions.invoke('invite-staff', body: {'name': name, 'phone': phone, 'email': email});
    if (r.status >= 400) throw Exception((r.data as Map?)?['error'] ?? 'invite_failed');
  }
}
