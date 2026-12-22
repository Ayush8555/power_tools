'use client';
import { flexRender, getCoreRowModel, getSortedRowModel, useReactTable, type ColumnDef, type SortingState } from '@tanstack/react-table';
import { useState, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { useRouter } from 'next/navigation';
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight } from 'lucide-react';
import { Button, cx, Empty, Loading } from './ui';

export type Col<T> = {
  id: string;
  header: ReactNode;
  cell: (row: T) => ReactNode;
  /** value used for sorting; leave out for not sortable */
  sort?: (row: T) => string | number;
  className?: string;
  /** shown as the card title on phones */
  main?: boolean;
  /** label on phone cards; '' hides it */
  label?: string;
};

/** Table on laptops, cards on phones (CSS in globals.css). */
export function DataTable<T>({ rows, cols, loading, empty, onRowClick, rowHref, rowClass, rowKey }: {
  rows: T[] | undefined; cols: Col<T>[]; loading?: boolean; empty?: ReactNode;
  onRowClick?: (row: T) => void; rowClass?: (row: T) => string | undefined; rowKey?: (row: T) => string;
  /** page a row opens: loaded ahead when the pointer or finger reaches the row, so the click opens it at once */
  rowHref?: (row: T) => string;
}) {
  const t = useTranslations('common');
  const router = useRouter();
  if (rowHref && !onRowClick) onRowClick = (r) => router.push(rowHref(r));
  const warm = rowHref ? (r: T) => router.prefetch(rowHref(r)) : undefined;
  const [sorting, setSorting] = useState<SortingState>([]);
  const columns: ColumnDef<T>[] = cols.map((c) => ({
    id: c.id,
    header: () => c.header,
    cell: (ctx) => c.cell(ctx.row.original),
    accessorFn: c.sort ?? (() => 0),
    enableSorting: !!c.sort,
  }));
  const table = useReactTable({
    data: rows ?? [], columns, state: { sorting }, onSortingChange: setSorting,
    getCoreRowModel: getCoreRowModel(), getSortedRowModel: getSortedRowModel(),
    getRowId: rowKey ? (r) => rowKey(r) : undefined,
  });
  if (loading && !rows) return <Loading />;
  if (!rows?.length) return <Empty text={empty ?? t('nothingHere')} />;
  return (
    <div className={cx('md:bg-surface md:border md:border-line md:rounded-card md:overflow-x-auto', loading && 'opacity-60')}>
      <table className="rtable w-full text-[15px] border-collapse">
        <thead>
          {table.getHeaderGroups().map((hg) => (
            <tr key={hg.id} className="border-b border-line">
              {hg.headers.map((h, i) => {
                const c = cols[i]; const s = h.column.getIsSorted();
                return (
                  <th key={h.id} className={cx('text-left text-[13px] font-semibold text-muted px-3 py-3 whitespace-nowrap', c.className)}>
                    {c.sort ? (
                      <button className="inline-flex items-center gap-1 hover:text-text" onClick={h.column.getToggleSortingHandler()}>
                        {flexRender(h.column.columnDef.header, h.getContext())}
                        {s === 'asc' ? <ArrowUp size={14} /> : s === 'desc' ? <ArrowDown size={14} /> : null}
                      </button>
                    ) : flexRender(h.column.columnDef.header, h.getContext())}
                  </th>
                );
              })}
            </tr>
          ))}
        </thead>
        <tbody>
          {table.getRowModel().rows.map((r) => (
            <tr key={r.id} onClick={onRowClick ? (e) => {
              if ((e.target as HTMLElement).closest('a,button,input,select,textarea,label')) return;
              onRowClick(r.original);
            } : undefined}
              onPointerEnter={warm ? () => warm(r.original) : undefined} onTouchStart={warm ? () => warm(r.original) : undefined}
              className={cx('md:border-b md:border-line last:border-0', onRowClick && 'cursor-pointer md:hover:bg-surface2', rowClass?.(r.original))}>
              {r.getVisibleCells().map((cell, i) => {
                const c = cols[i];
                return (
                  <td key={cell.id} data-label={c.main ? '' : (c.label ?? (typeof c.header === 'string' ? c.header : ''))}
                    className={cx('px-3 py-2.5 align-middle', c.main && 'cell-main', c.className)}>
                    {flexRender(cell.column.columnDef.cell, cell.getContext())}
                  </td>
                );
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export const PAGE = 50;
export function Pager({ page, setPage, count }: { page: number; setPage: (p: number) => void; count: number }) {
  const t = useTranslations('common');
  const pages = Math.max(1, Math.ceil(count / PAGE));
  if (pages <= 1) return null;
  return (
    <div className="flex items-center justify-between gap-3 mt-4">
      <span className="text-sm text-muted">{t('pageOf', { page: page + 1, pages, count })}</span>
      <div className="flex gap-2">
        <Button variant="outline" size="sm" disabled={page === 0} onClick={() => setPage(page - 1)} icon={<ChevronLeft size={16} />}>{t('prev')}</Button>
        <Button variant="outline" size="sm" disabled={page >= pages - 1} onClick={() => setPage(page + 1)}>{t('next')}<ChevronRight size={16} /></Button>
      </div>
    </div>
  );
}
