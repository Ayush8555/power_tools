import type { Metadata } from 'next';
import { PolicyPage } from '@/components/public/policy-page';

export const metadata: Metadata = { title: 'Privacy Policy', robots: { index: true, follow: true } };
export const revalidate = 300;
export default async function Privacy({ searchParams }: { searchParams: Promise<{ lang?: string }> }) {
  return <PolicyPage kind="privacy_policy" path="/privacy" lang={(await searchParams).lang} />;
}
