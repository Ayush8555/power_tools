'use client';
/**
 * Celebrations. The confetti code (canvas-confetti, ~6 KB) loads only the first time something is celebrated, so
 * no page loads slower. It draws on one canvas in a worker where the browser allows, and does nothing when the
 * computer asks for reduced motion.
 */
type Confetti = typeof import('canvas-confetti');
let lib: Promise<Confetti> | null = null;
const load = () => (lib ??= import('canvas-confetti').then((m) => (m.default ?? m) as Confetti));
const still = () => typeof window === 'undefined' || window.matchMedia('(prefers-reduced-motion: reduce)').matches;
const colors = ['#E8773F', '#C2410C', '#F5C542', '#2F9E6B', '#3B82F6', '#E85D9E', '#F5EEE1'];

/** Party poppers from both bottom corners plus a light shower: for the big moments (order done, customer approved…). */
export function celebrate() {
  if (still()) return;
  void load().then((c) => {
    const base = { colors, disableForReducedMotion: true, zIndex: 200, ticks: 220 };
    c({ ...base, particleCount: 90, angle: 60, spread: 60, startVelocity: 62, origin: { x: 0, y: 1 } });
    c({ ...base, particleCount: 90, angle: 120, spread: 60, startVelocity: 62, origin: { x: 1, y: 1 } });
    setTimeout(() => c({ ...base, particleCount: 60, spread: 160, startVelocity: 25, gravity: .8, origin: { x: .5, y: -.05 } }), 220);
  });
}

/** A small pop at a point on screen (x, y from 0 to 1): for an ordinary save. */
export function pop(x = .5, y = .5) {
  if (still()) return;
  void load().then((c) => c({ colors, particleCount: 28, spread: 70, startVelocity: 22, scalar: .8, ticks: 90, gravity: 1.1, origin: { x, y }, zIndex: 200, disableForReducedMotion: true }));
}
