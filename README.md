# Pot Master

SwiftUI iOS app for home poker circles — local SwiftData first, Supabase for cloud sync.

## Verified environment

- **Xcode:** 27.2 (Build 27B52), with iOS 26.4, 26.5, 27.0 and 27.2 simulator runtimes
- **macOS:** 26.6
- In Xcode 27 the Simulator window lives in **Device Hub** (`Xcode.app/Contents/Applications/DeviceHub.app`).

If `xcodebuild` says it "requires Xcode, but active developer directory … is a command line tools instance", point the command-line tools at Xcode once:

```bash
sudo xcode-select -s /Applications/Xcode.app
xcodebuild -version
xcrun simctl list devices available
```

(Or prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` instead.)

## Project

| Setting | Value |
|---------|--------|
| Path | `~/Projects/PokerLeader/` |
| Target | `PokerLeader` |
| Display name | Pot Master |
| Bundle ID | `com.potmaster.app` |
| Deployment | iOS 17.0+ |

## Open & run

1. In Terminal: `cd ~/Projects/PokerLeader && git checkout main && git pull origin main`
2. Open `~/Projects/PokerLeader/PokerLeader.xcodeproj` in Xcode.
3. Select an **iPhone** simulator.
4. Signing: Debug builds use a personal team (`M522KVN952`) so anyone can run on a device; Release and archives use the App Store team (`CU3B72FQ42`). Change the Debug team under Signing & Capabilities if you are building to your own device.
5. Press **Run** (⌘R). Clean the build folder (⇧⌘K) if you already had the app installed, then run again so you pick up files added on `main`.

CLI build and tests:

```bash
cd ~/Projects/PokerLeader
xcodebuild -scheme PokerLeader -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' build
xcodebuild -scheme PokerLeader -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' test
```

## Structure

See [Docs/PROJECT_STRUCTURE.md](Docs/PROJECT_STRUCTURE.md) for the folder map and the rules that keep it tidy.

## What works now (local)

- **Circles** home. Sample data (Uni Boys, London, Work) is only seeded when `Supabase.plist` is missing; with Supabase configured you start empty and sign in
- **Join a table** on the Circles tab (top of the list) and on a circle's detail page
- **Table** tab: the table you are at comes first — its code, Share, Edit, and **Open table** — with your buy-in, a join box, and any other tables underneath
- **Live in your circles** — on the Circles home and the Table tab, every open table hosted by someone in one of your circles, with a Join button, so nobody has to send a code
- **Your other tables** — listed under the open one; tap any one to edit its name, currency, or seat money
- **8-seat table** with a Play button after you save a buy-in and sit down — the table code sits next to the share button at the top, so you can read it out or tap it to copy without leaving the table
- **A real hand of hold'em** dealt by the app — two cards each, then the ante round, the flop, the turn, and the river, each asking you to bet, check, or fold
- **Cards are dealt, not just shown** — the dealer pitches one card at a time from the middle of the felt, round the table and then round again, each card turning over in the air as it lands. The board is spread a street at a time into the slots waiting for it, and a hand shown down turns over where it lies
- **One card under the table** holds everything a hand asks of you: your two cards, what they add up to, whose turn it is, and the buttons
- **Add money** while the table is being played — a stack in a hand belongs to that hand, so the money waits beside it and joins your stack as soon as the hand settles
- **Buy in again** when you run out: the table says you have nothing left and offers the button, for however much you want, whatever you first sat down with
- **Showdown**: everyone still in turns their cards over, the best five-card hand is read out ("Full house, kings full of twos"), and the pot lands in the winner's money on the table. The next hand deals itself — nobody has to tap through.
- **New session → Live table** (+ buy-in only, no voice/type)
- **Final stacks → Confirmation → Settlement → WhatsApp share**
- **History**, **Leaderboard**, **You** settings tab
- **SwiftData** persistence on device/simulator

## Supabase (cloud sync)

1. Create a project at [supabase.com](https://supabase.com).
2. In **Authentication → Providers**, keep **Anonymous sign-ins turned off**. The app never uses them, and leaving them on would let anyone with the public anon key get a signed-in token.
3. Run **every** migration in `supabase/migrations/`, oldest first — either `supabase db push` with the Supabase CLI, or paste each file into **SQL Editor** and click **Run**:

   | Migration | What it does |
   |-----------|--------------|
   | `20250623000000_initial_schema.sql` | Profiles, circles, members, sessions, friend requests |
   | `20250623120000_circle_members_user_index.sql` | Faster circle pull |
   | `20250623130000_circle_delete_policies.sql` | Owners can delete circles, members can leave |
   | `20250624120000_profile_display_name_unique.sql` | Unique real names |
   | `20250625120000_delete_own_account.sql` | In-app account deletion (required for release) |
   | `20260904120000_open_tables.sql` | Shared live tables and the atomic seat-merge function |
   | `20260905090000_open_tables_preflop_hand.sql` | Optional dedicated ante/hand columns |
   | `20261130120000_profile_payment_handles.sql` | Get paid usernames (the payment profile fails without it) |
   | `20261201120000_harden_rls.sql` | Locks writes to circle members / table players, freezes circle owners and table hosts, and shows payment usernames only to people who share a circle |

   **Rollout order for `20261201120000_harden_rls.sql`:** ship the app version that reads profiles by column list and payment usernames through `payment_profiles_for_handles` first, then run the migration. Older builds use `select *` on `profiles`, which the migration refuses. Try it on a branch or local Supabase project before production: create a circle, join one by invite code, add a guest, change a circle's currency, start a session, join a table and play a hand, and open a pay link.

4. Copy your project URL and anon key from **Project Settings → API**.
5. Duplicate `PokerLeader/Supabase.plist.example` as `PokerLeader/Supabase.plist` and paste your values:

```xml
<key>SUPABASE_URL</key>
<string>https://YOUR_PROJECT.supabase.co</string>
<key>SUPABASE_ANON_KEY</key>
<string>YOUR_ANON_KEY</string>
```

6. Build and run. The **You** tab shows **Cloud sync: Signed in** when configured and authenticated.

### Sign-in (required for cloud sync)

Enable these in Supabase **Authentication → Providers**:

- **Email** — for one-time passcode sign-in (edit the Magic Link email template to include `{{ .Token }}` so users receive a 6-digit code)
- **Apple** — for Sign in with Apple (add your Apple Services ID in Supabase; enable the capability in Xcode)
- **Google** — for Sign in with Google (create OAuth credentials in [Google Cloud Console](https://console.cloud.google.com/), add the client ID and secret in Supabase, and add `com.potmaster.app://auth-callback` under **Authentication → URL Configuration → Redirect URLs**)

In Xcode, enable **Sign in with Apple** under **Signing & Capabilities** for the PokerLeader target (entitlements file included).

On a new device: sign in with the **same account**, and your circles, sessions, and friend requests pull automatically.

If you see `Could not find the table 'public.open_tables' in the schema cache`, the live project is missing `20260904120000_open_tables.sql` — run it as above. Friends can then join from the share link, or type the 6-character table code on the Table tab. Without the optional pre-flop columns the app keeps the seats, ante and hand together in the `seats` JSON, so every signed-in device still sees the same pot.

**About `Supabase.plist`:** it is committed on purpose. The anon key is public by design — it ships inside every copy of the app — and what protects the data is row-level security (the migrations above), not the key. Never put the **service role** key in this file. After adding or editing it, use **Product → Clean Build Folder** (⇧⌘K), then run again so Xcode copies the file into the app.

Without `Supabase.plist`, the app still works locally with SwiftData only.

### Universal links

Release builds claim `applinks:potmaster.app`, so shared `https://potmaster.app/table/CODE` links open straight in the app. The site must serve `web/.well-known/apple-app-site-association` with no redirect and `Content-Type: application/json` (the Vercel and Netlify configs set this). After deploying, check:

```bash
curl -sI https://potmaster.app/.well-known/apple-app-site-association
```

It should answer `200` with `content-type: application/json`. The Associated Domains capability must also be enabled for `com.potmaster.app` in the Apple Developer portal (Xcode's automatic signing does this when you archive).