# Play Console › App content › Data safety: the answers

Fill the form in this order. Every answer matches the code and the privacy policy.

## Step 1: Data collection and security

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (HTTPS only; cleartext traffic is disabled in the manifest) |
| Which of the following methods of account creation does your app support? | **Username and password** (email + password, confirmed with an email code) |
| Do you provide a way for users to request that their data is deleted? | **Yes** — URL: `https://madina-powertools.vercel.app/delete-account` |

## Step 2: Data types

Tick only these. For every one: **Collected = Yes, Shared = No.**
("Shared" means given to another company for its own use. Our service providers, Supabase, Firebase, Sentry and Brevo, process data for us, which Play does not count as sharing. Giving the delivery address to the transport that carries the customer's own goods is done at the customer's request, which Play also does not count as sharing.)

| Category | Data type | Required or optional | Purposes |
|---|---|---|---|
| Personal info | **Name** | Required | App functionality, Account management |
| Personal info | **Email address** | Required | App functionality, Account management, Developer communications |
| Personal info | **Phone number** | Required | App functionality, Account management |
| Personal info | **Address** | Required | App functionality (delivery and challan) |
| Personal info | **Other info** (firm name, GSTIN) | Optional | App functionality, Account management |
| Financial info | **Purchase history** (bookings) | Required | App functionality |
| Photos and videos | **Photos** (profile and shop photo) | Optional | App functionality |
| Messages | **Other in-app messages** (help requests to the shop) | Optional | App functionality |
| App activity | **App interactions** (cart, saved items) | Required | App functionality |
| App info and performance | **Crash logs** | Required | Analytics (to fix crashes) |
| App info and performance | **Diagnostics** (app version, phone model, OS version) | Required | App functionality, Analytics |
| Device or other IDs | **Device or other IDs** (push notification token) | Required | App functionality (order notifications) |

For each type also answer:
- **Is this data processed ephemerally?** → No
- **Is this data required or can users choose?** → as in the table

Do **not** tick: Location, Contacts, Calendar, Web browsing, Audio, Files and docs, Health and fitness, Financial info › payment or credit info, Race, religion, sexual orientation, political views, Installed apps, Search history, Advertising ID.

## Step 3: Preview

The summary Play shows should read:
- *No data shared with third parties*
- *This app may collect these data types: Personal info, Financial info, Photos and videos, Messages, App activity, App info and performance, Device or other IDs*
- *Data is encrypted in transit*
- *You can request that data be deleted*

## If the app changes

Update this form **before** releasing a version that adds an SDK or a new data type (for example analytics or a payment gateway), and update the privacy policy in Settings › Policy pages at the same time.

## SDKs in the app and what they send (checked against the merged manifest)

| SDK | Sends | Covered by |
|---|---|---|
| Supabase (our own server) | account, bookings, photos | Personal info, Financial info, Photos, Messages, App activity |
| Firebase Cloud Messaging | push token, app instance ID | Device or other IDs |
| Sentry (only when `SENTRY_DSN` is set) | crash reports, device model, OS and app version | Crash logs, Diagnostics |
| Google ML Kit barcode scanning (on-device model) | anonymous performance and usage diagnostics to Google | Diagnostics |
| Brevo (server side, not in the app) | email address for sign-in codes | Email address |
