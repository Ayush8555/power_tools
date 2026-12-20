'use client';
import { sb } from './supabase/client';
import { must, useData } from './use-data';

export type Category = { id: string; name_en: string; name_hi: string | null; name_te: string | null; name_hil: string | null; icon_url: string | null; sort: number; is_active: boolean };
export type Sub = Category & { category_id: string; parent_id: string | null; image_url: string | null };
export type PriceCat = { id: string; name: string; note: string | null; sort: number; is_default: boolean; is_active: boolean };

/** Product categories, sub-categories and active price categories, loaded once per screen. */
export function useCatalog() {
  return useData(async () => {
    const s = sb();
    const [cats, subs, pcs] = await Promise.all([
      must<Category[]>(s.from('categories').select('*').order('sort').order('name_en')),
      must<Sub[]>(s.from('subcategories').select('*').order('sort').order('name_en')),
      must<PriceCat[]>(s.from('price_categories').select('*').eq('is_active', true).order('sort').order('name')),
    ]);
    return { cats, subs, pcs };
  }, []);
}

/** Every sub-category id under a product category or a sub-category (children included). */
export function subIds(subs: Sub[], categoryId?: string | null, subId?: string | null) {
  if (subId) return [subId, ...subs.filter((s) => s.parent_id === subId).map((s) => s.id)];
  if (categoryId) return subs.filter((s) => s.category_id === categoryId).map((s) => s.id);
  return null;
}
