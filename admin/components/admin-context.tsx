'use client';
import { createContext, useContext } from 'react';
import type { Locale } from '@/i18n/config';

export type Role = 'owner' | 'manager' | 'dispatch';
export type Me = { id: string; name: string; email: string | null; role: Role; language: Locale };

const Ctx = createContext<Me | null>(null);
export const AdminProvider = Ctx.Provider;
export function useMe() {
  const me = useContext(Ctx);
  if (!me) throw new Error('AdminProvider missing');
  return me;
}
/** Owner: everything. Manager: everything except admin users and settings. Dispatch: orders, challans, stock add only. */
export function can(role: Role, need: 'any' | 'manager' | 'owner') {
  if (need === 'any') return true;
  if (need === 'manager') return role === 'owner' || role === 'manager';
  return role === 'owner';
}
