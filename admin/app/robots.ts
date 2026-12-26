import type { MetadataRoute } from 'next';

// Search engines may read the public pages given to Google Play; the panel itself stays out of search.
export default function robots(): MetadataRoute.Robots {
  return { rules: { userAgent: '*', allow: ['/privacy', '/terms', '/delete-account'], disallow: '/' } };
}
