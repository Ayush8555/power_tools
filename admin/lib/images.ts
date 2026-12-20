'use client';
import { sb } from './supabase/client';

/** Resize in the browser to WebP (longest side = max). Photos never go up at full camera size. */
export async function toWebp(src: Blob, max: number, crop?: { x: number; y: number; width: number; height: number }, quality = 0.85): Promise<Blob> {
  const bmp = await createImageBitmap(src);
  const sx = crop?.x ?? 0, sy = crop?.y ?? 0, sw = crop?.width ?? bmp.width, sh = crop?.height ?? bmp.height;
  const scale = Math.min(1, max / Math.max(sw, sh));
  const w = Math.round(sw * scale), h = Math.round(sh * scale);
  const canvas = document.createElement('canvas');
  canvas.width = w; canvas.height = h;
  const ctx = canvas.getContext('2d')!;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(bmp, sx, sy, sw, sh, 0, 0, w, h);
  bmp.close();
  return new Promise((res, rej) => canvas.toBlob((b) => (b ? res(b) : rej(new Error('image'))), 'image/webp', quality));
}

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'img';

/** Uploads an 800 px image and a 300 px thumbnail to the public media bucket. Returns storage paths. */
export async function uploadProductImage(file: Blob, folder: string, name: string) {
  const stamp = Date.now().toString(36);
  const base = `${folder}/${slug(name)}-${stamp}`;
  const [big, small] = await Promise.all([toWebp(file, 800), toWebp(file, 300)]);
  const s = sb().storage.from('media');
  const a = await s.upload(`${base}.webp`, big, { contentType: 'image/webp', upsert: true, cacheControl: '31536000' });
  if (a.error) throw a.error;
  const b = await s.upload(`${base}-300.webp`, small, { contentType: 'image/webp', upsert: true, cacheControl: '31536000' });
  if (b.error) throw b.error;
  return { url: `${base}.webp`, thumb_url: `${base}-300.webp` };
}

/** One image (banner, category icon, reminder, logo). */
export async function uploadImage(file: Blob, folder: string, max = 1600, crop?: { x: number; y: number; width: number; height: number }) {
  const path = `${folder}/${Date.now().toString(36)}.webp`;
  const blob = await toWebp(file, max, crop);
  const { error } = await sb().storage.from('media').upload(path, blob, { contentType: 'image/webp', upsert: true, cacheControl: '31536000' });
  if (error) throw error;
  return path;
}

export async function uploadPdf(file: File, folder: string) {
  const path = `${folder}/${Date.now().toString(36)}-${slug(file.name.replace(/\.pdf$/i, ''))}.pdf`;
  const { error } = await sb().storage.from('media').upload(path, file, { contentType: 'application/pdf', cacheControl: '31536000' });
  if (error) throw error;
  return path;
}
