# Play Console › Policy › App content: the answers

Each section below matches one card on the **App content** page. Answer exactly as written; the answers match what the app really does (checked against the code, the Android manifest and the privacy policy).

---

## 1. Privacy policy

`https://madina-powertools.vercel.app/privacy`

The page is public, needs no sign-in, works in four languages (`?lang=hi`, `?lang=te`, `?lang=hi-Latn`) and has the shop name, address and phone at the bottom. The same text is inside the app (Profile › Privacy Policy, and on the sign-up screen). Edit it in the admin panel: Settings › Policy pages.

## 2. App access

**All or some functionality is restricted** → *Yes, login required.* Google's reviewers need a working login. Before you submit:

1. On the live system, sign up a retail account in the app with an email you control, e.g. `playreview@<shop domain>`, and a strong password.
2. Sign up a second account as a dealer, e.g. `playreview.dealer@<shop domain>`, then approve it in the admin panel (New Requests › Approve, Category 1).
3. In Play Console › App access › Add instructions, enter:

```
Name: Retail login
Username: playreview@<shop domain>
Password: <password>
Instructions: Sign in with this email and password. No code is needed after the first sign-in. Browse Products, add an item to the cart and tap Place Booking to see the booking flow. There is no payment in the app.

Name: Dealer login
Username: playreview.dealer@<shop domain>
Password: <password>
Instructions: Approved dealer account; shows wholesale prices and carton quantities.
```

Do not delete these two accounts while the app is on the store; Google re-checks updates with them.

## 3. Ads

**Does your app contain ads?** → **No.**
(The app has no ad SDK; the advertising ID permission is removed in the manifest.)

## 4. Content rating (IARC questionnaire)

- Email: the shop's email
- Category: **All other app types** (it is not a game)
- Violence, sexuality, language, controlled substances, gambling: **No** to every question
- Does the app let users interact or exchange content? → **No** (help messages go only to the shop, there is no chat between users)
- Does the app share the user's location? → **No**
- Does the app allow purchases of digital goods? → **No** (physical goods, paid offline)
- Unrestricted internet / web browser? → **No**

Expected rating: **Everyone / 3+ / PEGI 3**.

## 5. Target audience and content

- Target age: **18 and over** only.
- Could the app appeal to children? → **No.**
- (This matches section 9 of the privacy policy and section 1 of the terms.)

## 6. News app → **No**

## 7. COVID-19 contact tracing and status → **No / not applicable**

## 8. Data safety

See `data-safety.md` for the full form.

## 9. Government app → **No**

## 10. Financial features → **My app doesn't provide any financial features**
(Bookings are orders for goods, there is no payment, lending, wallet or crypto in the app.)

## 11. Health → **My app does not have any health features**

## 12. Account deletion

- Can users create an account in the app? → **Yes**
- Delete account URL: `https://madina-powertools.vercel.app/delete-account`
  (public page, no app needed. The customer confirms it is their account with their password or a 6-digit code sent to the account email; the request then reaches the admin panel under Account deletion. If they can no longer open that email, they can still send the request: it is marked *Not verified* and the shop calls them before deleting.)
- In the app: Profile › Delete my account.
- What is deleted and what is kept is written on both pages and in section 6 of the privacy policy.

## 13. Permissions declared in the app

| Permission | Why | Play declaration needed? |
|---|---|---|
| `INTERNET` | catalogue and bookings | no |
| `CAMERA` | scan a product QR code (Scan button) | no |
| `POST_NOTIFICATIONS` | order and stock updates | no |

The app does **not** ask for storage, photos/media, location, contacts, phone, SMS, background location or foreground services. Photos are picked through Android's system photo picker, which needs no permission, so the **Photo and video permissions** declaration does not apply. `AD_ID` is removed from the merged manifest.
