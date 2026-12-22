import type { NextConfig } from 'next';
import createNextIntlPlugin from 'next-intl/plugin';

const withNextIntl = createNextIntlPlugin('./i18n/request.ts');

// Content-Security-Policy: only this site and the Supabase project may load scripts, data and images.
// Next.js injects small inline scripts, so 'unsafe-inline' stays for scripts (no third-party script host is allowed);
// 'unsafe-eval' only in `next dev` (React Refresh). 'wasm-unsafe-eval' lets the challan PDF renderer (@react-pdf, yoga
// layout) compile its WebAssembly; it does not allow eval() of JavaScript. That module is embedded as a data: URL and
// fetched, so connect-src also lists data: and blob: (neither can send data to another site).
const supa = (() => { try { return new URL(process.env.NEXT_PUBLIC_SUPABASE_URL ?? ''); } catch { return null; } })();
const supaHttp = supa ? supa.origin : '';
const supaWs = supa ? `${supa.protocol === 'https:' ? 'wss:' : 'ws:'}//${supa.host}` : '';
const dev = process.env.NODE_ENV !== 'production';
const csp = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'${dev ? " 'unsafe-eval'" : ''}`,
  "style-src 'self' 'unsafe-inline'",
  `img-src 'self' data: blob: ${supaHttp}`.trim(),
  "font-src 'self' data:",
  `connect-src 'self' data: blob: ${supaHttp} ${supaWs}`.trim(),
  "frame-src 'self' blob:",
  "worker-src 'self' blob:",
  "object-src 'self' blob:",   // challan PDFs open from blob: URLs
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
  ...(supa?.protocol === 'https:' ? ['upgrade-insecure-requests'] : []),
].join('; ');

const config: NextConfig = {
  poweredByHeader: false,
  // Every panel screen loads its data in the browser, so the server part of a screen never changes: keep it for
  // 5 minutes after a visit or prefetch, and menu clicks open at once without asking Vercel again.
  experimental: { staleTimes: { dynamic: 300, static: 300 } },
  images: { unoptimized: true },
  async headers() {
    return [{
      source: '/(.*)',
      headers: [
        { key: 'X-Frame-Options', value: 'DENY' },
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
        { key: 'Permissions-Policy', value: 'camera=(), microphone=(), geolocation=()' },
        { key: 'Content-Security-Policy', value: csp },
        // browsers ignore HSTS on plain http (local testing); on the live https domain it pins https for 2 years
        { key: 'Strict-Transport-Security', value: 'max-age=63072000; includeSubDomains' },
      ],
    }];
  },
};

export default withNextIntl(config);
