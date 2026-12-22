'use client';
import { useEffect, useState, type CSSProperties } from 'react';
import { cx } from '@/components/ui';

/**
 * A line in handwriting that writes itself left to right (pure CSS, no script runs during the animation).
 * With `once`, it plays the first time in a browser tab and then just shows.
 */
export function HandWrite({ text, className, once, delay = 0, ms = 1400 }: { text: string; className?: string; once?: string; delay?: number; ms?: number }) {
  const [play, setPlay] = useState(!once);
  useEffect(() => {
    if (!once) return;
    try {
      if (!sessionStorage.getItem(`hw:${once}`)) { setPlay(true); sessionStorage.setItem(`hw:${once}`, '1'); }
    } catch { /* private mode: just show it */ }
  }, [once]);
  return (
    <span className={cx('hand inline-block', play && 'hand-write', className)}
      style={{ '--hw-ms': `${ms}ms`, '--hw-delay': `${delay}ms` } as CSSProperties}>
      {text}
    </span>
  );
}
