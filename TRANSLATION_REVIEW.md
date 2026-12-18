# Translation review

Text is in four languages. English is the source; the other three were written for this project, not machine-pasted.
Before launch, ask someone who speaks each language, and knows how a tools shop talks, to read the screens once.

| Where | Files | Keys |
|---|---|---|
| Customer app | `app/lib/l10n/app_en.arb`, `app_hi.arb`, `app_te.arb`, `app_hi_Latn.arb` | 265 each |
| Admin panel | `admin/messages/en.json`, `hi.json`, `te.json`, `hi-Latn.json` | 1301 each |

Both sides are checked automatically: a missing key or a wrong `{placeholder}` fails `app/test/l10n_test.dart` and `admin/scripts/check-i18n.mjs`.
What the checks can't see is whether a sentence sounds natural. That is what this review is for.

## Rules we followed

- **Shop words, not textbook words.** Trade words that dealers actually say stay in their everyday form:
  *challan, stock, order, carton, wholesale, retail, coupon* → चालान, स्टॉक, ऑर्डर… not सुपुर्दगी-पत्र or भंडार.
- **Hindi** uses simple Hindustani (दाम, बाकी सामान, मंज़ूरी), with nuqta where it is commonly written (ज़्यादा, फ़ोटो).
- **Telugu** keeps English trade words in Telugu script where that is how they are spoken (స్టాక్, చలాన్, ఆర్డర్).
- **Hinglish** (`hi-Latn`) is Hindi written in English letters the way people type on WhatsApp: *Cart mein daalein, Baaki items, Kisne kya badla*.
- Respectful forms everywhere (आप / మీరు / *aap*), short button text (1–3 words), no exclamation marks in errors.
- Product names, firm names and codes are never translated.

## Key words — check these first

| English | हिंदी | తెలుగు | Hinglish |
|---|---|---|---|
| Orders | ऑर्डर | ఆర్డర్లు | Orders |
| New Requests | नई रिक्वेस्ट | కొత్త అభ్యర్థనలు | Nayi requests |
| Challans | चालान | చలాన్లు | Challans |
| Pending Items | बाकी सामान | పెండింగ్ వస్తువులు | Baaki items |
| Stock & Prices | स्टॉक और दाम | స్టాక్ & ధరలు | Stock aur daam |
| Price Categories | प्राइस कैटेगरी | ధర కేటగిరీలు | Price categories |
| Packed | पैक | ప్యాక్ | Pack |
| Dispatched | भेज दिए | పంపబడింది | Dispatch |
| Generate Challan | चालान बनाएँ | చలాన్ తయారు చేయండి | Challan banayein |
| Add to Cart | कार्ट में जोड़ें | కార్ట్‌కు జోడించు | Cart mein daalein |
| Wholesale / Retail | थोक / रिटेल | హోల్‌సేల్ / రిటైల్ | Wholesale / Retail |

## Places to read with extra care

1. **Account decisions** the customer receives (approved, rejected with reason, blocked), in the app and in the emails sent by `send-push`.
2. **Price and money lines**: discount, minimum order value, "price changed since you added it", GST lines.
3. **Policy pages** (privacy, terms, about). The shop types these in Settings → Policy pages; they are the shop's own text, so a lawyer or the owner should approve them in every language.
4. **Telugu on small phones**: Telugu words are long. Check that the bottom bar, buttons and order status chips don't cut words. The screenshots in `app/test/goldens/` help.
5. **Hinglish spelling**: there is no standard; pick one spelling per word (e.g. *daalein* vs *dalein*) and keep it.

## How to change a translation

- App: edit `app/lib/l10n/app_<lang>.arb`, then `flutter gen-l10n`, then `flutter test test/l10n_test.dart`.
- Panel: edit `admin/messages/<lang>.json`, then `node scripts/check-i18n.mjs`.
- Keep `{name}`-style placeholders exactly as they are; move them within the sentence if the grammar needs it.

Reviewer sign-off:

| Language | Reviewed by | Date | Notes |
|---|---|---|---|
| हिंदी | | | |
| తెలుగు | | | |
| Hinglish | | | |
