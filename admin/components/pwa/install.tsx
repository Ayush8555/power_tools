'use client';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { useTranslations } from 'next-intl';
import { Download, X } from 'lucide-react';
import { cx } from '@/components/ui';

type PromptEvent = Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }> };

// The browser offers the install prompt once, often before a button is on screen: keep it here for any button to use.
let deferred: PromptEvent | null = null;
const subs = new Set<() => void>();
const emit = () => subs.forEach((f) => f());
const subscribe = (f: () => void) => { subs.add(f); return () => { subs.delete(f); }; };

/** Mounted once in the root layout: registers the service worker and catches the install prompt. */
export function PwaSetup() {
  useEffect(() => {
    if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});
    const onPrompt = (e: Event) => { e.preventDefault(); deferred = e as PromptEvent; emit(); };
    const onInstalled = () => { deferred = null; emit(); };
    window.addEventListener('beforeinstallprompt', onPrompt);
    window.addEventListener('appinstalled', onInstalled);
    return () => { window.removeEventListener('beforeinstallprompt', onPrompt); window.removeEventListener('appinstalled', onInstalled); };
  }, []);
  return null;
}

const standalone = () => typeof window !== 'undefined' &&
  (window.matchMedia('(display-mode: standalone)').matches || (navigator as unknown as { standalone?: boolean }).standalone === true);

/** "Install app" button. Hidden inside the installed app. Without a browser prompt (iPhone, Firefox, Safari) it shows the steps. */
export function InstallButton({ className, variant = 'light' }: { className?: string; variant?: 'light' | 'side' }) {
  const t = useTranslations('install');
  const prompt = useSyncExternalStore(subscribe, () => deferred, () => null);
  const [ready, setReady] = useState(false);
  const [inApp, setInApp] = useState(false);
  const [help, setHelp] = useState(false);
  useEffect(() => { setInApp(standalone()); setReady(true); }, []);
  if (!ready || inApp) return null;

  const click = async () => {
    if (prompt) {
      await prompt.prompt();
      const { outcome } = await prompt.userChoice;
      if (outcome === 'accepted') { deferred = null; emit(); }
    } else setHelp(true);
  };
  const ios = /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const safariMac = !ios && /^((?!chrome|android|edg).)*safari/i.test(navigator.userAgent);

  return (
    <>
      <button type="button" onClick={click}
        className={cx('inline-flex items-center justify-center gap-2 h-11 px-4 rounded-icon font-semibold text-[15px]',
          variant === 'side' ? 'w-full justify-start px-3 bg-side2 hover:opacity-90' : 'w-full border border-line bg-surface text-text', className)}>
        <Download size={18} strokeWidth={1.8} /><span className="truncate">{t('button')}</span>
      </button>
      {help && (
        <div className="fixed inset-0 z-[60] bg-black/45 grid place-items-center p-4" onClick={() => setHelp(false)}>
          <div role="dialog" aria-modal="true" className="bg-surface text-text rounded-card max-w-sm w-full p-5 grid gap-3" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-center justify-between">
              <span className="h-display text-[21px]">{t('title')}</span>
              <button className="w-11 h-11 inline-flex items-center justify-center" onClick={() => setHelp(false)} aria-label="close"><X size={20} /></button>
            </div>
            <p className="text-text2">{ios ? t('ios') : safariMac ? t('safari') : t('other')}</p>
          </div>
        </div>
      )}
    </>
  );
}
