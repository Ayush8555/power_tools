/** Turns a server error into a message key in the "err" group (plain words, PRD 7.0 rule 4). */
export function errKey(e: unknown): { key: string; values?: Record<string, string> } {
  const m = (e as { message?: string })?.message ?? String(e ?? '');
  const known = ['not_allowed', 'price_category_required', 'reason_required', 'discount_0_to_50', 'qty_required', 'confirm_first',
    'too_late_for_discount', 'amount_required', 'total_below_zero', 'too_late', 'bad_qty', 'no_items', 'not_found',
    'bookings_of_one_customer_only', 'price_must_be_above_0', 'name_and_email_required', 'unknown_report', 'not_enough_stock', 'email_in_use', 'service_key_missing', 'last_owner',
    'unverified_request', 'too_many_requests', 'bad_date', 'bad_rate', 'booking_closed', 'already_challaned', 'more_than_booked',
    'admin_login', 'customer_login'];
  const hc = m.match(/has_customers:(\d+)/);
  if (hc) return { key: 'has_customers', values: { n: hc[1] } };
  const bq = m.match(/bad_qty:(\S+)/);
  if (bq) return { key: 'bad_qty_code', values: { code: bq[1] } };
  if (/stock_after|stock_qty|check constraint.*stock/i.test(m)) return { key: 'not_enough_stock' };
  if (/duplicate key.*code|products_code/i.test(m)) return { key: 'code_taken' };
  if (/Failed to fetch|NetworkError|fetch failed/i.test(m)) return { key: 'offline' };
  if (/Invalid login/i.test(m)) return { key: 'bad_login' };
  for (const k of known) if (m.includes(k)) return { key: k };
  return { key: 'generic' };
}
