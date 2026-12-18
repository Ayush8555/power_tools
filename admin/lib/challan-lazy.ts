'use client';
// The PDF library is large; load it only when a challan PDF is actually made or opened.
type M = typeof import('@/components/challan-pdf');
const load = () => import('@/components/challan-pdf');
export const openChallanPdf = async (...a: Parameters<M['openChallanPdf']>) => (await load()).openChallanPdf(...a);
export const shareChallanWhatsApp = async (...a: Parameters<M['shareChallanWhatsApp']>) => (await load()).shareChallanWhatsApp(...a);
export const storeChallanPdf = async (...a: Parameters<M['storeChallanPdf']>) => (await load()).storeChallanPdf(...a);
