# App Store Connect fill sheet — Pot Master

Paste these values into App Store Connect. Do not submit for review until a build is uploaded.

## Identity

| Field | Value |
| --- | --- |
| Name | Pot Master |
| Subtitle | Track home poker nights |
| Bundle ID | `com.potmaster.app` |
| SKU | `potmaster` |
| Primary language | English (US) |
| Platform | iOS |
| Version | 1.0 |
| Copyright | 2026 Mathis Gad |
| Primary category | Entertainment |
| Secondary category | Lifestyle |
| Price | Free (no in-app purchases) |
| Kids category | No |
| Games / Casino | Do not use (would trigger gambling licensing) |

## Product page

### Promotional text

Run a clean home poker night. Track buy-ins, play at a shared table, and settle up with the fewest payments.

### Description

Pot Master helps home poker groups run a clean cash game night. Create a circle, invite players with a code, track buy-ins during the session, enter final stacks, and calculate the simplest settlement payments at the end.

Sit at a shared live table with up to eight seats. Deal a real hand of hold’em — hole cards, ante, flop, turn, and river — then show down and send the pot to the winner. Buy in again if you run out. The table code is right there to read out or copy.

When the night is over, enter final stacks, confirm the results, and share who pays whom. Payment links can use the PayPal, Venmo, Revolut, Monzo, or Cash App usernames people add under Get paid. Pot Master does not process payments; settlements are informational only.

Cloud sync keeps your circles, history, and leaderboard available across devices for invited players. Sign in with Apple, Google, or email. You can also use the app locally without an account.

### Keywords

```
poker,tracker,cash game,buy in,settlement,leaderboard,home game
```

### URLs

| Field | URL |
| --- | --- |
| Support | https://potmaster.app/support/ |
| Marketing | https://potmaster.app/ |
| Privacy Policy | https://potmaster.app/privacy/ |
| Terms of Service | https://potmaster.app/terms/ |

Markdown sources: `Docs/PrivacyPolicy.md`, `Docs/TermsOfService.md`. Deploy notes: `web/DEPLOY-potmaster.app.md`.

### What’s New (1.0)

Initial release of Pot Master. Create a circle, invite players, track buy-ins, play a shared table, and settle up at the end of the night.

## Screenshots and icon

iPhone 6.7" (1290 × 2796 PNG), upload in this order:

1. `Docs/AppStoreScreenshots/png/01.png`
2. `Docs/AppStoreScreenshots/png/02.png`
3. `Docs/AppStoreScreenshots/png/03.png`
4. `Docs/AppStoreScreenshots/png/04.png`
5. `Docs/AppStoreScreenshots/png/05.png`

App icon (1024 × 1024): `PokerLeader/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`

If App Store Connect requires 6.9" (1320 × 2868), these files will be rejected for that slot — keep them on 6.7". Skip iPad until iPad-sized shots exist.

## Age rating questionnaire

Expected computed rating: **13+** (infrequent simulated gambling + infrequent contests + user-generated content). Not Kids. Do not override higher unless the form requires it to match the 13+ terms.

### In-app controls

| Question | Answer |
| --- | --- |
| Parental Controls | No |
| Age Assurance | No |

### Capabilities

| Question | Answer |
| --- | --- |
| Unrestricted Web Access | No |
| User Generated Content | Yes (circle names, display names, handles, table names) |
| Social Media | No (private circles, no public feed) |
| Messaging and Chat | No |
| Advertising | No |
| Shared Location | No |
| Dating and Relationships | No |

### Mature themes

Profanity, Horror/Fear, Alcohol/Tobacco/Drugs: **None**

### Medical or wellness

Treatment information: **None**. Health or Wellness Topics: **No**

### Sexuality or nudity

Mature/Suggestive, Sexual Content, Graphic Sexual: **None**

### Violence

Cartoon/Fantasy, Realistic, Prolonged Graphic, Guns/Weapons: **None**

### Chance-based activities

| Question | Answer |
| --- | --- |
| Gambling (real money or cashable currency) | **No**. The app does not process payments or cash out chips. Settlements are informational only. |
| Simulated Gambling | **Infrequent** (playable hold’em with chips that cannot be cashed out in-app) |
| Contests | **Infrequent** (circle leaderboard rankings, no prizes from us) |
| Loot Boxes | No |

Age Categories and Override: **Not Applicable**

## App Privacy (nutrition label)

Privacy policy URL: https://potmaster.app/privacy/

- Collects data from this app: **Yes**
- Used for tracking: **No**
- Used for third-party advertising: **No**
- Used for developer’s advertising or marketing: **No**

All of the following are **linked to the user’s identity**, purpose **App Functionality** only:

| Category | Type | Why |
| --- | --- | --- |
| Contact Info | Email Address | Sign-in |
| Contact Info | Name | Display name / Apple / Google |
| Identifiers | User ID | Account id |
| User Content | Other User Content | Circles, sessions, tables, names |
| Financial Info | Other Financial Info | Optional PayPal / Venmo / Revolut / Monzo / Cash App usernames for payment links. We never see balances or process payments. |

Do **not** declare: Location, Health, Purchases, Payment Info (cards), Sensitive Info, Contacts, Browsing History, Search History, Usage Data, Diagnostics, Advertising Data.

Third parties that process this for app functionality: Supabase (auth/database), Apple (Sign in with Apple), Google (Sign in with Google).

## Export compliance / encryption

- Uses encryption: **Yes** (HTTPS / TLS only)
- Qualifies for exemption: **Yes**
- Custom / non-exempt cryptography: **No**
- `ITSAppUsesNonExemptEncryption`: **No** (exempt)

## App Review

| Field | Value |
| --- | --- |
| First name | Mathis |
| Last name | Gad |
| Email | gadmathis@gmail.com |
| Phone | Use the number already on the Apple Developer account. Do not invent one. |
| Sign-in required | No (cloud sync is optional) |
| Demo account | Leave blank. Reviewers can create a circle locally without signing in. |

### Review notes

Pot Master uses Supabase for optional cloud sync (Sign in with Apple, Google, and email OTP). The app does not process real-money payments; settlement results are informational only.

Test account (if needed): create a circle locally without signing in, or sign in with a reviewer account you create in Supabase Auth.

Account deletion is available in Settings → Account → Delete account.

## Content rights

The app does not contain third-party commercial content that needs extra licenses. User-generated names only.

## Pre-submission checklist

- [x] Run Supabase migration `20250625120000_delete_own_account.sql`
- [x] Deploy `web/` to **potmaster.app** (privacy, terms, support, and home all return 200)
- [ ] Set up **support@potmaster.app** email forwarding
- [x] Production `Supabase.plist` bundled in the repo for release builds
- [ ] Apple Sign In + Google OAuth configured in Supabase and Apple Developer
- [x] Privacy policy, terms, and support pages live at public URLs
- [ ] App Store Connect screenshots, age rating, and export compliance saved in the UI (answers above; not yet entered)
- [ ] Upload a 1.0 build, then submit for review
