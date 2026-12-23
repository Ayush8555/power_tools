import type { ReactNode } from 'react';
import { Cog, Drill } from 'lucide-react';
import { cx } from '@/components/ui';

/**
 * The dark workshop band: faint tool pattern, a warm glow, a slowly turning gear, a drill and twinkling sparks
 * (all CSS, drawn by the graphics card; nothing runs in script). Content goes on the left.
 */
export function WorkshopBand({ children, className, art = true }: { children: ReactNode; className?: string; art?: boolean }) {
  return (
    <section className={cx('workshop relative overflow-hidden rounded-card text-[#F2E2C8]', className)}>
      <div aria-hidden className="absolute -right-24 -top-24 w-[420px] h-[420px] rounded-full bg-[radial-gradient(circle,rgb(194_65_12/.38),transparent_65%)]" />
      {art && (
        <div aria-hidden className="absolute right-0 top-0 bottom-0 w-[46%] max-w-[360px] pointer-events-none">
          <Cog className="spin-slow absolute -right-10 top-1/2 -translate-y-1/2 text-[#E8773F]/30" size={230} strokeWidth={1.2} />
          {/* on a phone the text needs the room: only the faint gear stays */}
          <Drill className="float hidden sm:block absolute right-[22%] top-[22%] -rotate-12 text-[#F2E2C8]" size={92} strokeWidth={1.3} />
          <Sparks className="hidden sm:block" />
        </div>
      )}
      <div className="relative">{children}</div>
    </section>
  );
}

/** Four-point stars that twinkle one after another. */
export function Sparks({ className }: { className?: string }) {
  const spots = [[8, 22, 14], [62, 12, 10], [30, 70, 12], [78, 58, 9], [48, 40, 7], [88, 26, 8]];
  return (
    <div aria-hidden className={cx('absolute inset-0', className)}>
      {spots.map(([x, y, s], i) => (
        <svg key={i} className="spark absolute" style={{ left: `${x}%`, top: `${y}%`, width: s * 2, height: s * 2, animationDelay: `${i * 0.45}s` }} viewBox="0 0 20 20">
          <path d="M10 0Q10 10 20 10Q10 10 10 20Q10 10 0 10Q10 10 10 0Z" fill="#F5C542" />
        </svg>
      ))}
    </div>
  );
}
