# Pot Master — Project structure

```
PokerLeader/
├── App/
│   ├── PokerLeaderApp.swift      Entry point: model container, local migrations, deep links
│   ├── MainTabView.swift         Tab bar (Circles, History, Table, Board, You), sign-in and sync on launch
│   ├── AppRouter.swift           Navigation routes and pending deep-link state
│   └── LaunchIconSplash.swift
├── Core/
│   ├── Models/                   SwiftData @Model types, shared table + hand, cards
│   ├── Persistence/              ModelContainer, sample data, one-off data migrations
│   ├── Preferences/              UserDefaults: SettingsKey, currency, ordering and creator stores
│   ├── Poker/                    Dealing, betting rounds, hand evaluation, narration, seat geometry
│   ├── Money/                    Settlement, exchange rates, payment links, share messages
│   ├── Stats/                    Leaderboard, head-to-head, badges, per-player session stats
│   ├── Account/                  Sign-out/delete flows, display name and nickname checks
│   ├── Sharing/                  Circle and table invite links
│   ├── Supabase/                 Client setup, auth, sync service, database row types
│   ├── Extensions/               Money/date formatting, member display names
│   └── Theme/                    Colors and spacing
├── Repositories/                 Read/write SwiftData and push changes to Supabase
├── Features/
│   ├── Circles/                  Home, circle detail, new/join/edit circle
│   ├── Session/                  New session → live table → final stacks → confirmation
│   ├── Settlement/               Results, who pays whom, payment rows
│   ├── Table/                    Shared table: create/join, seats, felt, cards, playing a hand
│   ├── History/                  Settled games per circle
│   ├── Leaderboard/              All-time standings per circle
│   ├── Rivalry/                  Head-to-head between two players
│   ├── Notifications/            Notification center sheet
│   └── Profile/                  Profile tab, settings sheet, sign-in, onboarding, get paid
├── Components/                   SwiftUI views used by more than one feature
├── Resources/                    String catalog
└── Assets.xcassets/
```

## Rules

1. **Dependencies point down.** `Features` → `Repositories` → `Core`. Nothing in `Core` or
   `Repositories` refers to a type in `Features`.
2. **A component lives with its only user.** A view goes in `Components/` once a second
   feature needs it; until then it stays inside its feature folder.
3. **Pure logic stays out of views.** Settlement maths, poker rules and stats live in `Core`
   and are covered by `PokerLeaderTests/`.
4. **Settings keys are named once.** Any `UserDefaults` key read by more than one type is
   declared in `Core/Preferences/SettingsKey.swift`. A key owned by one type stays private to it.

## Data flow

1. **SwiftData** stores circles, members, sessions, players, payments and open tables.
2. **Repositories** read and write the model context, then push changes to Supabase.
3. **CloudSyncCoordinator** pulls everything for the signed-in account. `MainTabView` runs it
   once when sign-in state changes to signed in; screens call `syncAll` for pull-to-refresh.
4. **Views** use `@Query` for reads and repositories for writes.
