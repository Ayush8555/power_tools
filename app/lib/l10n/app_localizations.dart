import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_te.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of S
/// returned by `S.of(context)`.
///
/// Applications need to include `S.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: S.localizationsDelegates,
///   supportedLocales: S.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the S.supportedLocales
/// property.
abstract class S {
  S(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static S of(BuildContext context) {
    return Localizations.of<S>(context, S)!;
  }

  static const LocalizationsDelegate<S> delegate = _SDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale.fromSubtags(languageCode: 'hi', scriptCode: 'Latn'),
    Locale('te'),
  ];

  /// No description provided for @nav_home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get nav_home;

  /// No description provided for @nav_products.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get nav_products;

  /// No description provided for @nav_bookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get nav_bookings;

  /// No description provided for @nav_cart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get nav_cart;

  /// No description provided for @nav_pending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get nav_pending;

  /// No description provided for @search_hint.
  ///
  /// In en, this message translates to:
  /// **'Search by code or name'**
  String get search_hint;

  /// No description provided for @category_list.
  ///
  /// In en, this message translates to:
  /// **'Category List'**
  String get category_list;

  /// No description provided for @view_all.
  ///
  /// In en, this message translates to:
  /// **'View All'**
  String get view_all;

  /// No description provided for @sec_new.
  ///
  /// In en, this message translates to:
  /// **'New Arrivals'**
  String get sec_new;

  /// No description provided for @sec_trending.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get sec_trending;

  /// No description provided for @sec_my_top.
  ///
  /// In en, this message translates to:
  /// **'Your Most Bought'**
  String get sec_my_top;

  /// No description provided for @sec_offers.
  ///
  /// In en, this message translates to:
  /// **'Special Offers'**
  String get sec_offers;

  /// No description provided for @sec_best.
  ///
  /// In en, this message translates to:
  /// **'Best Sellers'**
  String get sec_best;

  /// No description provided for @code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get code;

  /// No description provided for @pcs_ctn.
  ///
  /// In en, this message translates to:
  /// **'Pcs/CTN'**
  String get pcs_ctn;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @buy_spares.
  ///
  /// In en, this message translates to:
  /// **'Buy Spares'**
  String get buy_spares;

  /// No description provided for @add_to_cart.
  ///
  /// In en, this message translates to:
  /// **'Add to Cart'**
  String get add_to_cart;

  /// No description provided for @out_of_stock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get out_of_stock;

  /// No description provided for @qty.
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get qty;

  /// No description provided for @special_instr.
  ///
  /// In en, this message translates to:
  /// **'Special instructions'**
  String get special_instr;

  /// No description provided for @place_booking.
  ///
  /// In en, this message translates to:
  /// **'Place Booking'**
  String get place_booking;

  /// No description provided for @booking_done.
  ///
  /// In en, this message translates to:
  /// **'Booking placed successfully'**
  String get booking_done;

  /// No description provided for @total_amount.
  ///
  /// In en, this message translates to:
  /// **'Total Amount'**
  String get total_amount;

  /// No description provided for @discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discount;

  /// No description provided for @tab_upcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get tab_upcoming;

  /// No description provided for @tab_completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get tab_completed;

  /// No description provided for @st_pending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get st_pending;

  /// No description provided for @st_confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get st_confirmed;

  /// No description provided for @st_packed.
  ///
  /// In en, this message translates to:
  /// **'Packed'**
  String get st_packed;

  /// No description provided for @st_dispatched.
  ///
  /// In en, this message translates to:
  /// **'Dispatched'**
  String get st_dispatched;

  /// No description provided for @st_completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get st_completed;

  /// No description provided for @st_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get st_cancelled;

  /// No description provided for @view_details.
  ///
  /// In en, this message translates to:
  /// **'View Details'**
  String get view_details;

  /// No description provided for @booking_id.
  ///
  /// In en, this message translates to:
  /// **'Booking ID'**
  String get booking_id;

  /// No description provided for @pending_qty.
  ///
  /// In en, this message translates to:
  /// **'Pending Qty'**
  String get pending_qty;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @dl_catalogue.
  ///
  /// In en, this message translates to:
  /// **'Download Catalogue'**
  String get dl_catalogue;

  /// No description provided for @dl_no_price.
  ///
  /// In en, this message translates to:
  /// **'Without price'**
  String get dl_no_price;

  /// No description provided for @dl_price.
  ///
  /// In en, this message translates to:
  /// **'With price'**
  String get dl_price;

  /// No description provided for @dl_margin.
  ///
  /// In en, this message translates to:
  /// **'With margin price'**
  String get dl_margin;

  /// No description provided for @dl_now.
  ///
  /// In en, this message translates to:
  /// **'Download Now'**
  String get dl_now;

  /// No description provided for @sign_in.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get sign_in;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @forgot_pw.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgot_pw;

  /// No description provided for @send_otp.
  ///
  /// In en, this message translates to:
  /// **'Send OTP'**
  String get send_otp;

  /// No description provided for @enter_otp.
  ///
  /// In en, this message translates to:
  /// **'Enter OTP'**
  String get enter_otp;

  /// No description provided for @create_acc.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get create_acc;

  /// No description provided for @i_am_retail.
  ///
  /// In en, this message translates to:
  /// **'I am a retail buyer'**
  String get i_am_retail;

  /// No description provided for @i_am_wholesale.
  ///
  /// In en, this message translates to:
  /// **'I am a wholesaler'**
  String get i_am_wholesale;

  /// No description provided for @wait_approval.
  ///
  /// In en, this message translates to:
  /// **'Your account is under review. We will inform you after approval.'**
  String get wait_approval;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @support.
  ///
  /// In en, this message translates to:
  /// **'Help & Support'**
  String get support;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @delete_acc.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get delete_acc;

  /// No description provided for @no_data.
  ///
  /// In en, this message translates to:
  /// **'No data found'**
  String get no_data;

  /// No description provided for @cart_empty.
  ///
  /// In en, this message translates to:
  /// **'Your cart is empty'**
  String get cart_empty;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'You are offline'**
  String get offline;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @slow_net.
  ///
  /// In en, this message translates to:
  /// **'Internet is slow. Please try again.'**
  String get slow_net;

  /// No description provided for @booking_unsure.
  ///
  /// In en, this message translates to:
  /// **'The connection dropped while booking. Please check My Bookings before booking again.'**
  String get booking_unsure;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @greet_namaste.
  ///
  /// In en, this message translates to:
  /// **'Namaste, {name}'**
  String greet_namaste(Object name);

  /// No description provided for @greet_salam.
  ///
  /// In en, this message translates to:
  /// **'Assalamu Alaikum, {name}'**
  String greet_salam(Object name);

  /// No description provided for @welcome_back.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcome_back;

  /// No description provided for @new_here.
  ///
  /// In en, this message translates to:
  /// **'New here?'**
  String get new_here;

  /// No description provided for @privacy_policy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacy_policy;

  /// No description provided for @terms.
  ///
  /// In en, this message translates to:
  /// **'Terms & Conditions'**
  String get terms;

  /// No description provided for @about_us.
  ///
  /// In en, this message translates to:
  /// **'About Us'**
  String get about_us;

  /// No description provided for @sign_in_error.
  ///
  /// In en, this message translates to:
  /// **'Wrong email or password'**
  String get sign_in_error;

  /// No description provided for @acc_blocked.
  ///
  /// In en, this message translates to:
  /// **'Your account is blocked. Please call us.'**
  String get acc_blocked;

  /// No description provided for @acc_rejected.
  ///
  /// In en, this message translates to:
  /// **'Account not approved'**
  String get acc_rejected;

  /// No description provided for @reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get reason;

  /// No description provided for @email_not_confirmed.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your email first'**
  String get email_not_confirmed;

  /// No description provided for @i_am_a.
  ///
  /// In en, this message translates to:
  /// **'I am a'**
  String get i_am_a;

  /// No description provided for @retail_title.
  ///
  /// In en, this message translates to:
  /// **'Retail buyer'**
  String get retail_title;

  /// No description provided for @retail_sub.
  ///
  /// In en, this message translates to:
  /// **'Buy single pieces'**
  String get retail_sub;

  /// No description provided for @wholesale_title.
  ///
  /// In en, this message translates to:
  /// **'Wholesaler / Dealer'**
  String get wholesale_title;

  /// No description provided for @wholesale_sub.
  ///
  /// In en, this message translates to:
  /// **'Buy in bulk for your shop'**
  String get wholesale_sub;

  /// No description provided for @owner_name.
  ///
  /// In en, this message translates to:
  /// **'Owner name'**
  String get owner_name;

  /// No description provided for @mobile.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get mobile;

  /// No description provided for @confirm_password.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirm_password;

  /// No description provided for @pw_rule.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters, with a letter and a number'**
  String get pw_rule;

  /// No description provided for @city.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get city;

  /// No description provided for @pincode.
  ///
  /// In en, this message translates to:
  /// **'Pincode'**
  String get pincode;

  /// No description provided for @firm_name.
  ///
  /// In en, this message translates to:
  /// **'Firm / shop name'**
  String get firm_name;

  /// No description provided for @gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get gstin;

  /// No description provided for @gstin_opt.
  ///
  /// In en, this message translates to:
  /// **'GSTIN (optional)'**
  String get gstin_opt;

  /// No description provided for @shop_address.
  ///
  /// In en, this message translates to:
  /// **'Full shop address'**
  String get shop_address;

  /// No description provided for @address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get address;

  /// No description provided for @shop_photo_opt.
  ///
  /// In en, this message translates to:
  /// **'Shop photo (optional)'**
  String get shop_photo_opt;

  /// No description provided for @add_photo.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get add_photo;

  /// No description provided for @change_photo.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get change_photo;

  /// No description provided for @agree_terms.
  ///
  /// In en, this message translates to:
  /// **'I agree to the Terms and Privacy Policy'**
  String get agree_terms;

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get required;

  /// No description provided for @invalid_email.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email'**
  String get invalid_email;

  /// No description provided for @invalid_mobile.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 10-digit Indian mobile number (starts with 6, 7, 8 or 9)'**
  String get invalid_mobile;

  /// No description provided for @invalid_pincode.
  ///
  /// In en, this message translates to:
  /// **'Enter a 6-digit pincode'**
  String get invalid_pincode;

  /// No description provided for @invalid_gstin.
  ///
  /// In en, this message translates to:
  /// **'This GSTIN does not look right'**
  String get invalid_gstin;

  /// No description provided for @pw_mismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get pw_mismatch;

  /// No description provided for @must_agree.
  ///
  /// In en, this message translates to:
  /// **'Please accept the Terms and Privacy Policy'**
  String get must_agree;

  /// No description provided for @otp_sent_to.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to {email}'**
  String otp_sent_to(Object email);

  /// No description provided for @resend_in.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds} s'**
  String resend_in(Object seconds);

  /// No description provided for @resend.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get resend;

  /// No description provided for @verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verify;

  /// No description provided for @wrong_otp.
  ///
  /// In en, this message translates to:
  /// **'Wrong or expired code'**
  String get wrong_otp;

  /// No description provided for @email_in_use.
  ///
  /// In en, this message translates to:
  /// **'This email already has an account'**
  String get email_in_use;

  /// No description provided for @mobile_in_use.
  ///
  /// In en, this message translates to:
  /// **'This mobile number is already registered'**
  String get mobile_in_use;

  /// No description provided for @too_many_tries.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Please wait and try again.'**
  String get too_many_tries;

  /// No description provided for @your_details.
  ///
  /// In en, this message translates to:
  /// **'Your details'**
  String get your_details;

  /// No description provided for @call_us.
  ///
  /// In en, this message translates to:
  /// **'Call us'**
  String get call_us;

  /// No description provided for @whatsapp_us.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp us'**
  String get whatsapp_us;

  /// No description provided for @new_password.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get new_password;

  /// No description provided for @update_password.
  ///
  /// In en, this message translates to:
  /// **'Update password'**
  String get update_password;

  /// No description provided for @password_updated.
  ///
  /// In en, this message translates to:
  /// **'Password updated'**
  String get password_updated;

  /// No description provided for @catalog.
  ///
  /// In en, this message translates to:
  /// **'CATALOG'**
  String get catalog;

  /// No description provided for @help.
  ///
  /// In en, this message translates to:
  /// **'HELP'**
  String get help;

  /// No description provided for @new_tag.
  ///
  /// In en, this message translates to:
  /// **'NEW'**
  String get new_tag;

  /// No description provided for @view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get view;

  /// No description provided for @my_orders.
  ///
  /// In en, this message translates to:
  /// **'My Orders'**
  String get my_orders;

  /// No description provided for @booking_pending_items.
  ///
  /// In en, this message translates to:
  /// **'Booking Pending Items'**
  String get booking_pending_items;

  /// No description provided for @my_user_list.
  ///
  /// In en, this message translates to:
  /// **'My User List'**
  String get my_user_list;

  /// No description provided for @app_version.
  ///
  /// In en, this message translates to:
  /// **'Version {v}'**
  String app_version(Object v);

  /// No description provided for @search_here.
  ///
  /// In en, this message translates to:
  /// **'Search here…'**
  String get search_here;

  /// No description provided for @loading_more.
  ///
  /// In en, this message translates to:
  /// **'Loading more tools'**
  String get loading_more;

  /// No description provided for @specs.
  ///
  /// In en, this message translates to:
  /// **'Specifications'**
  String get specs;

  /// No description provided for @warranty.
  ///
  /// In en, this message translates to:
  /// **'Warranty'**
  String get warranty;

  /// No description provided for @warranty_months.
  ///
  /// In en, this message translates to:
  /// **'{n} months'**
  String warranty_months(Object n);

  /// No description provided for @spare_parts.
  ///
  /// In en, this message translates to:
  /// **'Spare parts'**
  String get spare_parts;

  /// No description provided for @notify_me.
  ///
  /// In en, this message translates to:
  /// **'Notify me'**
  String get notify_me;

  /// No description provided for @notify_set.
  ///
  /// In en, this message translates to:
  /// **'We will tell you when it is back'**
  String get notify_set;

  /// No description provided for @notify_on.
  ///
  /// In en, this message translates to:
  /// **'Alert on'**
  String get notify_on;

  /// No description provided for @in_stock.
  ///
  /// In en, this message translates to:
  /// **'In stock'**
  String get in_stock;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get copied;

  /// No description provided for @mrp.
  ///
  /// In en, this message translates to:
  /// **'MRP'**
  String get mrp;

  /// No description provided for @item_note.
  ///
  /// In en, this message translates to:
  /// **'Note for this item'**
  String get item_note;

  /// No description provided for @added_to_cart.
  ///
  /// In en, this message translates to:
  /// **'Added to cart'**
  String get added_to_cart;

  /// No description provided for @min_qty.
  ///
  /// In en, this message translates to:
  /// **'Minimum {n} pcs'**
  String min_qty(Object n);

  /// No description provided for @step_qty.
  ///
  /// In en, this message translates to:
  /// **'In steps of {n}'**
  String step_qty(Object n);

  /// No description provided for @update_cart.
  ///
  /// In en, this message translates to:
  /// **'Update cart'**
  String get update_cart;

  /// No description provided for @recent.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recent;

  /// No description provided for @type_2.
  ///
  /// In en, this message translates to:
  /// **'Type at least 2 letters'**
  String get type_2;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @scan_title.
  ///
  /// In en, this message translates to:
  /// **'Scan product QR'**
  String get scan_title;

  /// No description provided for @camera_reason.
  ///
  /// In en, this message translates to:
  /// **'The camera is used only to scan the QR code on product labels.'**
  String get camera_reason;

  /// No description provided for @allow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// No description provided for @camera_denied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission is off. Turn it on in phone settings.'**
  String get camera_denied;

  /// No description provided for @not_found_code.
  ///
  /// In en, this message translates to:
  /// **'No product with code {code}'**
  String not_found_code(Object code);

  /// No description provided for @point_camera.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the QR on the label'**
  String get point_camera;

  /// No description provided for @preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing PDF…'**
  String get preparing;

  /// No description provided for @cart_title.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get cart_title;

  /// No description provided for @items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get items;

  /// No description provided for @subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get subtotal;

  /// No description provided for @you_saved.
  ///
  /// In en, this message translates to:
  /// **'You saved {amount} with your special discount'**
  String you_saved(Object amount);

  /// No description provided for @coupon.
  ///
  /// In en, this message translates to:
  /// **'Coupon'**
  String get coupon;

  /// No description provided for @coupon_hint.
  ///
  /// In en, this message translates to:
  /// **'Coupon code'**
  String get coupon_hint;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @coupon_invalid.
  ///
  /// In en, this message translates to:
  /// **'This coupon is not valid'**
  String get coupon_invalid;

  /// No description provided for @coupon_used.
  ///
  /// In en, this message translates to:
  /// **'This coupon is already used'**
  String get coupon_used;

  /// No description provided for @coupon_min.
  ///
  /// In en, this message translates to:
  /// **'Add more items to use this coupon'**
  String get coupon_min;

  /// No description provided for @confirm_booking_title.
  ///
  /// In en, this message translates to:
  /// **'Place this booking?'**
  String get confirm_booking_title;

  /// No description provided for @confirm_booking_msg.
  ///
  /// In en, this message translates to:
  /// **'Total {amount}. Payment is offline, as agreed with us.'**
  String confirm_booking_msg(Object amount);

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @min_order.
  ///
  /// In en, this message translates to:
  /// **'Minimum order value is {amount}'**
  String min_order(Object amount);

  /// No description provided for @needs_internet.
  ///
  /// In en, this message translates to:
  /// **'Internet is needed to place a booking'**
  String get needs_internet;

  /// No description provided for @prices_updated.
  ///
  /// In en, this message translates to:
  /// **'Prices updated'**
  String get prices_updated;

  /// No description provided for @go_home.
  ///
  /// In en, this message translates to:
  /// **'Go to Home'**
  String get go_home;

  /// No description provided for @view_booking.
  ///
  /// In en, this message translates to:
  /// **'View booking'**
  String get view_booking;

  /// No description provided for @cart_empty_sub.
  ///
  /// In en, this message translates to:
  /// **'Add products to your cart from the catalogue'**
  String get cart_empty_sub;

  /// No description provided for @browse_products.
  ///
  /// In en, this message translates to:
  /// **'Browse products'**
  String get browse_products;

  /// No description provided for @cart_note_hint.
  ///
  /// In en, this message translates to:
  /// **'Write any instruction for this booking'**
  String get cart_note_hint;

  /// No description provided for @placed_at.
  ///
  /// In en, this message translates to:
  /// **'Placed at'**
  String get placed_at;

  /// No description provided for @order_status.
  ///
  /// In en, this message translates to:
  /// **'Order Status'**
  String get order_status;

  /// No description provided for @dispatcher_details.
  ///
  /// In en, this message translates to:
  /// **'Dispatcher Details'**
  String get dispatcher_details;

  /// No description provided for @transport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get transport;

  /// No description provided for @vehicle_no.
  ///
  /// In en, this message translates to:
  /// **'Vehicle no.'**
  String get vehicle_no;

  /// No description provided for @lr_no.
  ///
  /// In en, this message translates to:
  /// **'LR no.'**
  String get lr_no;

  /// No description provided for @remarks.
  ///
  /// In en, this message translates to:
  /// **'Remarks'**
  String get remarks;

  /// No description provided for @document.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get document;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @challan.
  ///
  /// In en, this message translates to:
  /// **'Challan'**
  String get challan;

  /// No description provided for @cancel_booking.
  ///
  /// In en, this message translates to:
  /// **'Cancel booking'**
  String get cancel_booking;

  /// No description provided for @cancel_confirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this booking?'**
  String get cancel_confirm;

  /// No description provided for @cancel_reason_hint.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get cancel_reason_hint;

  /// No description provided for @booking_document.
  ///
  /// In en, this message translates to:
  /// **'Booking document'**
  String get booking_document;

  /// No description provided for @items_count.
  ///
  /// In en, this message translates to:
  /// **'{n} items'**
  String items_count(Object n);

  /// No description provided for @price_x_qty.
  ///
  /// In en, this message translates to:
  /// **'Price {price} × {qty} = {total}'**
  String price_x_qty(Object price, Object qty, Object total);

  /// No description provided for @cart_instructions.
  ///
  /// In en, this message translates to:
  /// **'Your instructions for this order'**
  String get cart_instructions;

  /// No description provided for @extra_discount.
  ///
  /// In en, this message translates to:
  /// **'Extra discount'**
  String get extra_discount;

  /// No description provided for @coupon_discount.
  ///
  /// In en, this message translates to:
  /// **'Coupon discount'**
  String get coupon_discount;

  /// No description provided for @dispatched_qty.
  ///
  /// In en, this message translates to:
  /// **'Dispatched {n}'**
  String dispatched_qty(Object n);

  /// No description provided for @from_booking.
  ///
  /// In en, this message translates to:
  /// **'From booking #{no}'**
  String from_booking(Object no);

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @earlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get earlier;

  /// No description provided for @mark_all_read.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get mark_all_read;

  /// No description provided for @edit_profile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get edit_profile;

  /// No description provided for @change_request_sent.
  ///
  /// In en, this message translates to:
  /// **'Your change request is sent. {shop} will update it soon.'**
  String change_request_sent(String shop);

  /// No description provided for @change_pending.
  ///
  /// In en, this message translates to:
  /// **'Your change request is waiting for {shop}'**
  String change_pending(String shop);

  /// No description provided for @change_password.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get change_password;

  /// No description provided for @current_password.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get current_password;

  /// No description provided for @wrong_password.
  ///
  /// In en, this message translates to:
  /// **'Password is wrong'**
  String get wrong_password;

  /// No description provided for @notification_settings.
  ///
  /// In en, this message translates to:
  /// **'Notification settings'**
  String get notification_settings;

  /// No description provided for @offers_reminders.
  ///
  /// In en, this message translates to:
  /// **'Offers and reminders'**
  String get offers_reminders;

  /// No description provided for @order_updates_always.
  ///
  /// In en, this message translates to:
  /// **'Order updates are always on'**
  String get order_updates_always;

  /// No description provided for @theme_system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get theme_system;

  /// No description provided for @theme_light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get theme_light;

  /// No description provided for @theme_dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get theme_dark;

  /// No description provided for @apply_wholesale.
  ///
  /// In en, this message translates to:
  /// **'Apply as wholesaler'**
  String get apply_wholesale;

  /// No description provided for @applied_wholesale.
  ///
  /// In en, this message translates to:
  /// **'Your wholesaler request is with {shop}'**
  String applied_wholesale(String shop);

  /// No description provided for @add_user.
  ///
  /// In en, this message translates to:
  /// **'Add user'**
  String get add_user;

  /// No description provided for @staff_name.
  ///
  /// In en, this message translates to:
  /// **'Staff name'**
  String get staff_name;

  /// No description provided for @invite_sent.
  ///
  /// In en, this message translates to:
  /// **'Invite sent to {email}'**
  String invite_sent(Object email);

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @owner_role.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get owner_role;

  /// No description provided for @staff_role.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get staff_role;

  /// No description provided for @call.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get call;

  /// No description provided for @whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get whatsapp;

  /// No description provided for @write_to_us.
  ///
  /// In en, this message translates to:
  /// **'Write to us'**
  String get write_to_us;

  /// No description provided for @subject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get subject;

  /// No description provided for @message.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get message;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @ticket_sent.
  ///
  /// In en, this message translates to:
  /// **'We got your request. We will reply soon.'**
  String get ticket_sent;

  /// No description provided for @my_requests.
  ///
  /// In en, this message translates to:
  /// **'My requests'**
  String get my_requests;

  /// No description provided for @replied.
  ///
  /// In en, this message translates to:
  /// **'Replied'**
  String get replied;

  /// No description provided for @open_status.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open_status;

  /// No description provided for @closed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get closed;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @delete_what_deleted.
  ///
  /// In en, this message translates to:
  /// **'What we delete'**
  String get delete_what_deleted;

  /// No description provided for @delete_deleted_list.
  ///
  /// In en, this message translates to:
  /// **'Your profile, login and saved data: name, phone, email, address, photos, cart and alerts.'**
  String get delete_deleted_list;

  /// No description provided for @delete_what_kept.
  ///
  /// In en, this message translates to:
  /// **'What we keep'**
  String get delete_what_kept;

  /// No description provided for @delete_kept_list.
  ///
  /// In en, this message translates to:
  /// **'Booking and challan records needed for GST, with your name removed.'**
  String get delete_kept_list;

  /// No description provided for @delete_when_title.
  ///
  /// In en, this message translates to:
  /// **'How long it takes'**
  String get delete_when_title;

  /// No description provided for @delete_when.
  ///
  /// In en, this message translates to:
  /// **'We finish the deletion within 7 days and email you.'**
  String get delete_when;

  /// No description provided for @delete_confirm_pw.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to confirm'**
  String get delete_confirm_pw;

  /// No description provided for @delete_done.
  ///
  /// In en, this message translates to:
  /// **'Request sent. Your account will be deleted within 7 days.'**
  String get delete_done;

  /// No description provided for @notif_perm_title.
  ///
  /// In en, this message translates to:
  /// **'Get updates about your orders'**
  String get notif_perm_title;

  /// No description provided for @notif_perm_body.
  ///
  /// In en, this message translates to:
  /// **'We tell you when your booking is confirmed, packed and dispatched, and when stock is back.'**
  String get notif_perm_body;

  /// No description provided for @allow_notifications.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications'**
  String get allow_notifications;

  /// No description provided for @not_now.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get not_now;

  /// No description provided for @error_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get error_generic;

  /// No description provided for @item_unavailable.
  ///
  /// In en, this message translates to:
  /// **'{code} is not available now'**
  String item_unavailable(Object code);

  /// No description provided for @min_qty_error.
  ///
  /// In en, this message translates to:
  /// **'Minimum quantity for {code} is {n}'**
  String min_qty_error(Object code, Object n);

  /// No description provided for @not_enough_stock.
  ///
  /// In en, this message translates to:
  /// **'Not enough stock for {code}'**
  String not_enough_stock(Object code);

  /// No description provided for @too_many.
  ///
  /// In en, this message translates to:
  /// **'Please wait a minute and try again'**
  String get too_many;

  /// No description provided for @force_update_title.
  ///
  /// In en, this message translates to:
  /// **'Please update the app'**
  String get force_update_title;

  /// No description provided for @force_update_body.
  ///
  /// In en, this message translates to:
  /// **'A new version is needed to keep ordering.'**
  String get force_update_body;

  /// No description provided for @update_now.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get update_now;

  /// No description provided for @pcs.
  ///
  /// In en, this message translates to:
  /// **'pcs'**
  String get pcs;

  /// No description provided for @categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @not_available.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get not_available;

  /// No description provided for @account_type.
  ///
  /// In en, this message translates to:
  /// **'Account type'**
  String get account_type;

  /// No description provided for @retail.
  ///
  /// In en, this message translates to:
  /// **'Retail'**
  String get retail;

  /// No description provided for @wholesale.
  ///
  /// In en, this message translates to:
  /// **'Wholesale'**
  String get wholesale;

  /// No description provided for @customer_code.
  ///
  /// In en, this message translates to:
  /// **'Customer code'**
  String get customer_code;

  /// No description provided for @alt_phone.
  ///
  /// In en, this message translates to:
  /// **'Other phone'**
  String get alt_phone;

  /// No description provided for @state.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get state;

  /// No description provided for @contact.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get contact;

  /// No description provided for @reset_password_needed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please reset your password with \"Forgot password\".'**
  String get reset_password_needed;

  /// No description provided for @invite_pending.
  ///
  /// In en, this message translates to:
  /// **'Invited – waiting to join'**
  String get invite_pending;

  /// No description provided for @invite_failed.
  ///
  /// In en, this message translates to:
  /// **'Could not invite this email. It may already have an account or a sign-up in progress.'**
  String get invite_failed;

  /// No description provided for @welcome_line.
  ///
  /// In en, this message translates to:
  /// **'Welcome! The right tool for every job'**
  String get welcome_line;

  /// No description provided for @wait_step1.
  ///
  /// In en, this message translates to:
  /// **'Account made'**
  String get wait_step1;

  /// No description provided for @wait_step2.
  ///
  /// In en, this message translates to:
  /// **'The shop is checking your details'**
  String get wait_step2;

  /// No description provided for @wait_step3.
  ///
  /// In en, this message translates to:
  /// **'Start booking tools'**
  String get wait_step3;

  /// No description provided for @line_pending.
  ///
  /// In en, this message translates to:
  /// **'The shop has your order'**
  String get line_pending;

  /// No description provided for @line_confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed — getting it ready'**
  String get line_confirmed;

  /// No description provided for @line_packed.
  ///
  /// In en, this message translates to:
  /// **'Packed and ready to go'**
  String get line_packed;

  /// No description provided for @line_dispatched.
  ///
  /// In en, this message translates to:
  /// **'On the way to you!'**
  String get line_dispatched;

  /// No description provided for @line_completed.
  ///
  /// In en, this message translates to:
  /// **'Delivered — thank you!'**
  String get line_completed;

  /// No description provided for @line_cancelled.
  ///
  /// In en, this message translates to:
  /// **'This order was cancelled'**
  String get line_cancelled;

  /// No description provided for @search_idle.
  ///
  /// In en, this message translates to:
  /// **'Find any tool by its name or code'**
  String get search_idle;

  /// No description provided for @dark_mode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get dark_mode;

  /// No description provided for @otp_code_sent.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code to'**
  String get otp_code_sent;
}

class _SDelegate extends LocalizationsDelegate<S> {
  const _SDelegate();

  @override
  Future<S> load(Locale locale) {
    return SynchronousFuture<S>(lookupS(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'te'].contains(locale.languageCode);

  @override
  bool shouldReload(_SDelegate old) => false;
}

S lookupS(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'hi':
      {
        switch (locale.scriptCode) {
          case 'Latn':
            return SHiLatn();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return SEn();
    case 'hi':
      return SHi();
    case 'te':
      return STe();
  }

  throw FlutterError(
    'S.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
