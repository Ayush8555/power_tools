import type { MetadataRoute } from 'next';
import { DEFAULT_SHOP } from '@/lib/shop-name';

/** Lets the panel be installed as an app (Chrome / Edge "Install", iPhone "Add to Home Screen"). */
export default function manifest(): MetadataRoute.Manifest {
  return {
    id: '/',
    name: `${DEFAULT_SHOP} Admin`,
    short_name: 'Madina Admin',
    description: 'Orders, stock, prices and customers of your shop.',
    start_url: '/',
    scope: '/',
    display: 'standalone',
    background_color: '#1B1712',
    theme_color: '#1B1712',
    icons: [
      { src: '/icon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
      { src: '/icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
      { src: '/icon-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
    ],
  };
}
