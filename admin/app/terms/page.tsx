import type { Metadata } from 'next';
import { PolicyPage } from '@/components/public/policy-page';

export const metadata: Metadata = { title: 'Terms', robots: { index: true, follow: true } };
export const revalidate = 300;
export default async function Terms({ searchParams }: { searchParams: Promise<{ lang?: string }> }) {
  return <PolicyPage kind="terms" path="/terms" lang={(await searchParams).lang} />;
}
