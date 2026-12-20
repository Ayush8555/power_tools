'use client';
import { useCallback, useState } from 'react';
import Cropper, { type Area } from 'react-easy-crop';
import { useTranslations } from 'next-intl';
import { ImagePlus, Trash2 } from 'lucide-react';
import { mediaUrl } from '@/lib/supabase/client';
import { uploadImage } from '@/lib/images';
import { useToast } from './toast';
import { Button, Dialog, Spinner, cx } from './ui';

/** Single image with optional fixed crop (banners 16:7). Value is a storage path in the media bucket. */
export function ImageInput({ value, onChange, folder, aspect, max = 1600, label }: { value: string | null; onChange: (p: string | null) => void; folder: string; aspect?: number; max?: number; label?: string }) {
  const t = useTranslations('img');
  const toast = useToast();
  const [file, setFile] = useState<File | null>(null);
  const [src, setSrc] = useState<string | null>(null);
  const [crop, setCrop] = useState({ x: 0, y: 0 }); const [zoom, setZoom] = useState(1);
  const [area, setArea] = useState<Area | null>(null);
  const [busy, setBusy] = useState(false);
  const pick = (f: File) => {
    if (!f.type.startsWith('image/')) return toast.error({ message: 'image' });
    if (aspect) { setFile(f); setSrc(URL.createObjectURL(f)); setZoom(1); setCrop({ x: 0, y: 0 }); }
    else upload(f);
  };
  const upload = async (f: Blob, a?: Area) => {
    setBusy(true);
    try { onChange(await uploadImage(f, folder, max, a)); setFile(null); setSrc(null); } catch (e) { toast.error(e); }
    setBusy(false);
  };
  const onDone = useCallback((_: Area, px: Area) => setArea(px), []);
  const url = mediaUrl(value);
  return (
    <div>
      <div className={cx('relative bg-tile rounded-card overflow-hidden border border-line flex items-center justify-center', !url && 'border-dashed')}
        style={{ aspectRatio: aspect ? String(aspect) : '1', maxWidth: !aspect ? 180 : aspect <= 1 ? 220 : 560 }}
        onDragOver={(e) => e.preventDefault()} onDrop={(e) => { e.preventDefault(); const f = e.dataTransfer.files?.[0]; if (f) pick(f); }}>
        {url ? <img src={url} alt={label ?? ''} className="w-full h-full object-cover" /> : (
          <label className="flex flex-col items-center gap-1 text-muted cursor-pointer p-4 text-center">
            <ImagePlus size={28} /><span className="text-sm font-semibold">{t('choose')}</span>
            {aspect && <span className="text-[12px]">{t('cropNote')}</span>}
            <input type="file" accept="image/*" className="hidden" onChange={(e) => e.target.files?.[0] && pick(e.target.files[0])} />
          </label>
        )}
        {busy && <div className="absolute inset-0 bg-surface/70 flex items-center justify-center"><Spinner /></div>}
      </div>
      {url && (
        <div className="flex gap-2 mt-2">
          <label className="inline-flex items-center gap-2 h-9 px-3 rounded-sm border border-primary2 bg-surface text-sm font-semibold cursor-pointer">
            <ImagePlus size={16} />{t('change')}
            <input type="file" accept="image/*" className="hidden" onChange={(e) => e.target.files?.[0] && pick(e.target.files[0])} />
          </label>
          <Button size="sm" variant="ghost" className="text-danger" icon={<Trash2 size={16} />} onClick={() => onChange(null)}>{t('remove')}</Button>
        </div>
      )}
      {src && file && (
        <Dialog open onClose={() => { setSrc(null); setFile(null); }} title={t('crop')} wide
          footer={<><Button variant="outline" onClick={() => { setSrc(null); setFile(null); }}>{t('cancel')}</Button><Button busy={busy} onClick={() => upload(file, area ?? undefined)}>{t('use')}</Button></>}>
          <div className="relative w-full h-[50dvh] bg-primary rounded-card overflow-hidden">
            <Cropper image={src} crop={crop} zoom={zoom} aspect={aspect} onCropChange={setCrop} onZoomChange={setZoom} onCropComplete={onDone} />
          </div>
          <input type="range" min={1} max={3} step={0.05} value={zoom} onChange={(e) => setZoom(Number(e.target.value))} className="w-full mt-3 accent-[var(--accent)]" aria-label={t('zoom')} />
        </Dialog>
      )}
    </div>
  );
}
