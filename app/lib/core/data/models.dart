import '../util/format.dart';

/// Names typed by the admin in 4 languages; empty ones fall back to English.
String pickLang(Map<String, dynamic> j, String base, String lang) {
  final key = switch (lang) { 'hi' => '${base}_hi', 'te' => '${base}_te', 'hi_Latn' => '${base}_hil', _ => '${base}_en' };
  final v = (j[key] as String?)?.trim() ?? '';
  return v.isNotEmpty ? v : (j['${base}_en'] as String? ?? '');
}

/// One row of v_catalogue: only the caller's own price, never other prices or categories.
class Product {
  Product(this.j);
  final Map<String, dynamic> j;

  /// Products already shown in a list or opened (newest last, at most 400): a product page opens at once with
  /// these details while the full ones load behind it.
  static final seen = <String, Product>{};
  static void remember(Iterable<Product> ps) {
    for (final p in ps) {
      final id = p.j['id'];
      if (id is! String) continue;
      final old = seen.remove(id);
      // a short list entry never replaces the full page details already known
      seen[id] = old != null && old.j.containsKey('images') && !p.j.containsKey('images') ? old : p;
    }
    while (seen.length > 400) {
      seen.remove(seen.keys.first);
    }
  }

  String get id => j['id'] as String;
  String get code => j['code'] as String? ?? '';
  String name(String lang) => pickLang(j, 'name', lang);
  String specs(String lang) => pickLang(j, 'specs', lang);
  String? get subcategoryId => j['subcategory_id'] as String?;
  String get kind => j['kind'] as String? ?? 'machine';
  String? get brand => j['brand'] as String?;
  int? get pcsPerCtn => j['pcs_per_ctn'] as int?;
  int get minQty => (j['min_qty'] as int?) ?? 1;
  int get step => (j['qty_step'] as int?) ?? 1;
  int? get warrantyMonths => j['warranty_months'] as int?;
  num get price => numOf(j['my_price']);
  num? get mrp => j['mrp'] == null ? null : numOf(j['mrp']);
  bool get inStock => j['in_stock'] == true;
  String? get imageUrl => j['image_url'] as String?;
  String? get thumbUrl => (j['thumb_url'] as String?) ?? imageUrl;
  int get imageCount => (j['image_count'] as int?) ?? 0;
  bool get hasSpares => j['has_spares'] == true;
  List<String> get images => ((j['images'] as List?) ?? const []).map((e) => (e as Map)['url'] as String).toList();
  bool get alertSet => j['alert_set'] == true;

  /// First valid quantity when adding: the minimum, rounded up to a whole step.
  int get firstQty {
    final m = minQty < 1 ? 1 : minQty;
    return step <= 1 ? m : ((m + step - 1) ~/ step) * step;
  }
}

class CartLine {
  CartLine(this.j);
  final Map<String, dynamic> j;
  String get productId => j['product_id'] as String;
  int get qty => j['qty'] as int;
  String? get note => j['item_note'] as String?;
  String get code => j['code'] as String? ?? '';
  String name(String lang) => pickLang(j, 'name', lang);
  num get price => numOf(j['my_price']);
  num get lineTotal => numOf(j['line_total']);
  bool get inStock => j['in_stock'] == true;
  String? get thumbUrl => j['thumb_url'] as String?;
  int? get pcsPerCtn => j['pcs_per_ctn'] as int?;
  int get minQty => (j['min_qty'] as int?) ?? 1;
  int get step => (j['qty_step'] as int?) ?? 1;
}

class CartSummary {
  CartSummary(this.j);
  final Map<String, dynamic> j;
  int get items => (j['items'] as int?) ?? 0;
  num get subtotal => numOf(j['subtotal']);
  num get saved => numOf(j['saved']);
  num get couponDiscount => numOf(j['coupon_discount']);
  String? get couponError => j['coupon_error'] as String?;
  num get total => numOf(j['total']);
  num get minOrder => numOf(j['min_order_value']);
}

const bookingSteps = ['pending', 'confirmed', 'packed', 'dispatched', 'completed'];

class Booking {
  Booking(this.j);
  final Map<String, dynamic> j;
  String get id => j['id'] as String;
  int get no => j['booking_no'] as int;
  String get status => j['status'] as String;
  num get total => numOf(j['total_amount']);
  num get subtotal => numOf(j['subtotal']);
  num get specialSaved => numOf(j['special_discount_amt']);
  num get extraDiscount => numOf(j['extra_discount_amt']);
  String? get extraNote => j['extra_discount_note'] as String?;
  num get couponDiscount => numOf(j['coupon_discount_amt']);
  String? get couponCode => j['coupon_code'] as String?;
  String? get cartNote => j['cart_note'] as String?;
  String? get cancelReason => j['cancel_reason'] as String?;
  DateTime get placedAt => parseDate(j['placed_at']) ?? DateTime.now();
  String get customerLine => j['customer_line'] as String? ?? '';
  int get itemCount => (j['item_count'] as int?) ?? 0;
  String? get firstItem => j['first_item'] as String?;
  String? get firstThumb => j['first_thumb'] as String?;
  bool get isOpen => !['completed', 'cancelled'].contains(status);
  int get stepIndex => bookingSteps.indexOf(status);

  List<Map<String, dynamic>> get items => ((j['items'] as List?) ?? const []).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get timeline => ((j['timeline'] as List?) ?? const []).cast<Map<String, dynamic>>();
  Map<String, dynamic>? get dispatch => j['dispatch'] as Map<String, dynamic>?;
  List<Map<String, dynamic>> get challans => ((j['challans'] as List?) ?? const []).cast<Map<String, dynamic>>();
  Map<String, dynamic> get customer => (j['customer'] as Map<String, dynamic>?) ?? const {};
}

class PendingItem {
  PendingItem(this.j);
  final Map<String, dynamic> j;
  String get id => j['id'] as String;
  String get productId => j['product_id'] as String;
  int get pendingQty => j['pending_qty'] as int;
  String get code => j['code'] as String? ?? '';
  String name(String lang) => pickLang(j, 'name', lang);
  num get price => numOf(j['my_price']);
  bool get inStock => j['in_stock'] == true;
  String? get thumbUrl => j['thumb_url'] as String?;
  int? get pcsPerCtn => j['pcs_per_ctn'] as int?;
  int? get bookingNo => j['booking_no'] as int?;
}

class AppNotification {
  AppNotification(this.j);
  final Map<String, dynamic> j;
  String get id => j['id'] as String;
  String get type => j['type'] as String;
  String get title => j['title'] as String? ?? '';
  String get body => j['body'] as String? ?? '';
  String? get imageUrl => j['image_url'] as String?;
  String get linkType => j['link_type'] as String? ?? 'none';
  String? get linkValue => j['link_value'] as String?;
  bool get isRead => j['is_read'] == true;
  DateTime get at => parseDate(j['created_at']) ?? DateTime.now();
}

/// my_profile(): the customer's own data. Never contains a price category.
class Profile {
  Profile(this.j);
  final Map<String, dynamic> j;
  String get status => j['status'] as String? ?? 'pending_approval';
  String get type => j['type'] as String? ?? 'retail';
  bool get isWholesale => type == 'wholesale';
  bool get isActive => status == 'active';
  String? get requestedType => j['requested_type'] as String?;
  String? get rejectReason => j['reject_reason'] as String?;
  String get ownerName => j['owner_name'] as String? ?? '';
  String get userName => j['user_name'] as String? ?? ownerName;
  String? get firmName => j['firm_name'] as String?;
  String get displayName => (firmName?.isNotEmpty ?? false) ? firmName! : ownerName;
  String get role => j['role'] as String? ?? 'owner';
  bool get isOwner => role == 'owner';
  String? get email => j['email'] as String?;
  String? get phone => j['phone'] as String?;
  String? get altPhone => j['alt_phone'] as String?;
  String? get gstin => j['gstin'] as String?;
  String? get address => j['address'] as String?;
  String? get city => j['city'] as String?;
  String? get state => j['state'] as String?;
  String? get pincode => j['pincode'] as String?;
  String? get photoUrl => j['photo_url'] as String?;
  String? get shopPhotoUrl => j['shop_photo_url'] as String?;
  String get greeting => j['greeting'] as String? ?? 'namaste';
  bool get hasSpecialDiscount => j['has_special_discount'] == true;
  String get language => j['language'] as String? ?? 'en';
  bool get offersPush => j['offers_push'] != false;
  int? get customerCode => j['customer_code'] as int?;
  bool get pendingChange => j['pending_change'] == true;
  bool get pendingDeletion => j['pending_deletion'] == true;
  bool get appliedWholesale => type == 'retail' && requestedType == 'wholesale';

  String get initials {
    final parts = ownerName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : (parts.first.length > 1 ? parts.first[1] : ''))).toUpperCase();
  }
}

class CategoryNode {
  CategoryNode(this.j);
  final Map<String, dynamic> j;
  String get id => j['id'] as String;
  String get name => j['name'] as String? ?? '';
  String? get image => (j['icon_url'] ?? j['image_url']) as String?;
  List<CategoryNode> get subcategories => ((j['subcategories'] as List?) ?? const []).map((e) => CategoryNode(e as Map<String, dynamic>)).toList();
  List<CategoryNode> get children => ((j['children'] as List?) ?? const []).map((e) => CategoryNode(e as Map<String, dynamic>)).toList();
}

class HomeSection {
  HomeSection(this.j);
  final Map<String, dynamic> j;
  String get key => j['key'] as String;
  String get title => j['title'] as String? ?? '';
  List<Product> get products => ((j['products'] as List?) ?? const []).map((e) => Product(e as Map<String, dynamic>)).toList();
}

class HomeFeed {
  HomeFeed(this.j);
  final Map<String, dynamic> j;
  Profile get profile => Profile((j['profile'] as Map<String, dynamic>?) ?? const {});
  Map<String, dynamic> get settings => (j['settings'] as Map<String, dynamic>?) ?? const {};
  List<Map<String, dynamic>> get banners => ((j['banners'] as List?) ?? const []).cast<Map<String, dynamic>>();
  List<Product> get slides => ((j['slides'] as List?) ?? const []).map((e) => Product(e as Map<String, dynamic>)).toList();
  List<CategoryNode> get categories => ((j['categories'] as List?) ?? const []).map((e) => CategoryNode(e as Map<String, dynamic>)).toList();
  List<Map<String, dynamic>> get catalogues => ((j['catalogues'] as List?) ?? const []).cast<Map<String, dynamic>>();
  List<HomeSection> get sections => ((j['sections'] as List?) ?? const []).map((e) => HomeSection(e as Map<String, dynamic>)).toList();
  Map<String, dynamic>? get reminder => j['reminder'] as Map<String, dynamic>?;
  int get unread => (j['unread'] as int?) ?? 0;
  int get cartCount => (j['cart_count'] as int?) ?? 0;
  int get pendingCount => (j['pending_count'] as int?) ?? 0;
}
