export type Reminder = {
  id: string; title_en: string; title_hi: string | null; title_te: string | null; title_hil: string | null;
  message_en: string; message_hi: string | null; message_te: string | null; message_hil: string | null; image_url: string | null;
  button_text_en: string | null; button_text_hi: string | null; button_text_te: string | null; button_text_hil: string | null;
  link_type: 'none' | 'product' | 'subcategory' | 'url'; link_value: string | null;
  audience: 'all' | 'retail' | 'wholesale' | 'price_category' | 'customers'; audience_ids: string[];
  show_mode: 'once' | 'every_open' | 'daily'; starts_at: string; ends_at: string | null; priority: number; also_push: boolean; pushed_at: string | null;
  status: 'draft' | 'published' | 'stopped'; created_at: string;
};

export function reminderState(r: Pick<Reminder, 'status' | 'starts_at' | 'ends_at'>) {
  if (r.status !== 'published') return r.status;
  const now = Date.now();
  if (new Date(r.starts_at).getTime() > now) return 'scheduled';
  if (r.ends_at && new Date(r.ends_at).getTime() < now) return 'ended';
  return 'live';
}
