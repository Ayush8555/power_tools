// Transactional email through Resend (RESEND_API_KEY, MAIL_FROM like "Madina Power Tools <no-reply@your-domain>").
export async function sendMail(to: string, subject: string, html: string) {
  const key = Deno.env.get('RESEND_API_KEY');
  if (!key || !to) return false;
  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from: Deno.env.get('MAIL_FROM'), to, subject, html }),
  });
  return res.ok;
}

const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

/** Kraft-coloured email body. `lines` are plain text paragraphs. */
export function kraftMail(brand: string, title: string, lines: string[], footer = '') {
  return `<!doctype html><html><body style="margin:0;background:#E9DFCC;font-family:'IBM Plex Sans',Arial,sans-serif;color:#1B1712">
<table width="100%" cellpadding="0" cellspacing="0" style="background:#E9DFCC;padding:24px 0"><tr><td align="center">
<table width="520" cellpadding="0" cellspacing="0" style="background:#F6EFE2;border:1px solid #D2C3A6;border-radius:10px">
<tr><td style="background:#1B1712;color:#F5EEE1;padding:16px 24px;border-radius:10px 10px 0 0;font-weight:800;letter-spacing:.5px;text-transform:uppercase">${esc(brand)}</td></tr>
<tr><td style="padding:24px"><h1 style="margin:0 0 12px;font-size:20px">${esc(title)}</h1>
${lines.map((l) => `<p style="margin:0 0 10px;font-size:15px;line-height:1.5;color:#3D352A">${esc(l)}</p>`).join('')}
</td></tr>
<tr><td style="padding:12px 24px;border-top:1px solid #D2C3A6;font-size:12px;color:#746A5A">${esc(footer)}</td></tr>
</table></td></tr></table></body></html>`;
}
