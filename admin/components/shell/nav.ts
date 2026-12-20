import { LayoutDashboard, UserPlus, ShoppingBag, Users, Boxes, Package, FolderTree, Tags, FileText, Clock, Image as ImageIcon,
  BellRing, Send, TicketPercent, LifeBuoy, BarChart3, ShieldCheck, Settings, History, UserX, type LucideIcon } from 'lucide-react';

export type NavItem = { href: string; key: string; icon: LucideIcon; need: 'any' | 'manager' | 'owner'; dispatch?: boolean; badge?: 'requests' | 'orders' };

/** Sidebar order fixed by PRD 7.1. dispatch = visible to the Dispatch role. */
export const NAV: NavItem[] = [
  { href: '/', key: 'dashboard', icon: LayoutDashboard, need: 'manager' },
  { href: '/requests', key: 'requests', icon: UserPlus, need: 'manager', badge: 'requests' },
  { href: '/orders', key: 'orders', icon: ShoppingBag, need: 'any', dispatch: true, badge: 'orders' },
  { href: '/customers', key: 'customers', icon: Users, need: 'manager' },
  { href: '/stock', key: 'stock', icon: Boxes, need: 'any', dispatch: true },
  { href: '/products', key: 'products', icon: Package, need: 'manager' },
  { href: '/categories', key: 'categories', icon: FolderTree, need: 'manager' },
  { href: '/price-categories', key: 'priceCategories', icon: Tags, need: 'manager' },
  { href: '/challans', key: 'challans', icon: FileText, need: 'any', dispatch: true },
  { href: '/pending', key: 'pending', icon: Clock, need: 'any', dispatch: true },
  { href: '/home-banners', key: 'home', icon: ImageIcon, need: 'manager' },
  { href: '/reminders', key: 'reminders', icon: BellRing, need: 'manager' },
  { href: '/notifications', key: 'notifications', icon: Send, need: 'manager' },
  { href: '/coupons', key: 'coupons', icon: TicketPercent, need: 'manager' },
  { href: '/help', key: 'help', icon: LifeBuoy, need: 'any', dispatch: true },
  { href: '/reports', key: 'reports', icon: BarChart3, need: 'manager' },
  { href: '/admins', key: 'admins', icon: ShieldCheck, need: 'owner' },
  { href: '/settings', key: 'settings', icon: Settings, need: 'owner' },
  { href: '/activity', key: 'activity', icon: History, need: 'manager' },
  { href: '/settings/deletion', key: 'deletion', icon: UserX, need: 'manager' },
];

/** Phone bottom bar (PRD 7.0 rule 7). */
export const BOTTOM = ['/', '/orders', '/stock', '/customers'];

/** May this role open this page? Uses the sidebar item the path sits under (longest match),
 *  so typing a URL gives the same answer as the menu. Paths outside the sidebar are left to the page. */
export function pathAllowed(role: 'owner' | 'manager' | 'dispatch', path: string): boolean {
  const item = NAV.filter((n) => (n.href === '/' ? path === '/' : path === n.href || path.startsWith(n.href + '/')))
    .sort((a, b) => b.href.length - a.href.length)[0];
  if (!item) return true;
  if (role === 'dispatch') return !!item.dispatch;
  if (item.need === 'owner') return role === 'owner';
  return true;
}
