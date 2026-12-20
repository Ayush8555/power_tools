'use client';
import { useTranslations } from 'next-intl';
import { Chip, ChipRow, Input } from './ui';
import type { Period } from '@/lib/format';

export function PeriodPicker({ value, onChange, from, to, setFrom, setTo }: {
  value: Period; onChange: (p: Period) => void; from: string; to: string; setFrom: (v: string) => void; setTo: (v: string) => void;
}) {
  const t = useTranslations('period');
  return (
    <div className="flex flex-wrap items-center gap-2 min-w-0 max-w-full">
      <ChipRow>
        {(['today', 'week', 'month', 'year', 'custom'] as Period[]).map((p) => <Chip key={p} active={value === p} onClick={() => onChange(p)}>{t(p)}</Chip>)}
      </ChipRow>
      {value === 'custom' && (
        <div className="flex items-center gap-2">
          <Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className="!w-auto" aria-label={t('from')} />
          <span className="text-muted">–</span>
          <Input type="date" value={to} onChange={(e) => setTo(e.target.value)} className="!w-auto" aria-label={t('to')} />
        </div>
      )}
    </div>
  );
}
