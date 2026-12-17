import { redirect } from 'next/navigation';
import { currentAdmin } from '@/lib/supabase/server';
import { Shell } from '@/components/shell/shell';
import type { Me } from '@/components/admin-context';

export default async function PanelLayout({ children }: { children: React.ReactNode }) {
  const me = await currentAdmin();
  if (!me) redirect('/login?denied=1');
  return <Shell me={me as Me}>{children}</Shell>;
}
