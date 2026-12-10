# Player parity: website → mobile app

What a **player** can do on the website (`chat-frontend`) that the Flutter app can't yet.
Compared from source code on 2026-12-10. Staff features are out of scope for now.

Size: **S** = about one screen or less, **M** = a few screens, **L** = substantial work.

## Already in the app

Login (with remember me), register, OTP verification, forgot password, change password,
change email, profile picture, player ID verification, chat (attachments, replies, typing,
edit, delete, pin), support chat, groups (create, discover, join), agent search,
push notifications for chat, basic post feed and post detail, list of active events.

## Phase 1: Foundation

- [x] **Fix chat notification taps** (S). The backend change made on 2026-12-10 sends `/chat?room_id=N`; the app only understands `/chat/N` (`notification_service.dart`). Add `room_id` to the push data in the backend so old app versions work too, and accept both formats in the app.
- [x] **New bottom navigation** (S): Home, Games, Posts, Community, Profile, matching the website. Settings moves under Profile.
- [x] **Shared data layer** (M): models and services for XP, points, streaks.
- [x] **Username setup** (S) for accounts that still need one. API: `/api/auth/username/`
- [x] **First-run onboarding** (M): suggested players, welcome popup. API: `/api/social/onboarding/state/`, `/api/social/suggestions/*`

- [x] **Fix session refresh** (S, found during Phase 1). The app reads the refreshed token from the wrong place in the response, doesn't save the rotated refresh token, and never refreshes on GET requests, so players are likely logged out after 12 hours (`api_client.dart`).

## Phase 2: Progression and rewards

- [x] **Rollin Points** (M): balance, history (All / Earned / Spent / Redemptions), ways to earn. API: `/api/points/balance|info|ledger/`
- [x] **Redeem points** (M): request form and redemption status. API: `/api/points/redeem/`, `/api/points/redemptions/`
- [x] **Login streak** (M): daily check-in, progress, streak redemption and history. API: `/api/rewards/streak/*`
- [x] **Daily challenges** (M): summary, next up, tabs, completed list. API: `/api/xp/daily-progress/`
- [x] **Rollin Levels** (S): rank tiers, tier detail, how XP works. API: `/api/xp/rank-tiers/`, `/api/xp/status/`
- [x] **Leaderboards** (M): Top XP, Biggest wins, Most active; week / month / all time; per game; podium and own position. API: `/api/leaderboards/`
- [x] **Celebration popups** (S): level up, daily login reward, streak progress. API: `/api/xp/acknowledge-level-up/`
- [x] **Scratch / win reward redemption** (M): opened from a signed link, so it needs Android deep linking. API: `/api/rewards/scratch-redemptions/`

## Phase 3: Home and profile

- [x] **New player home** (L): progress card, streak, points, today's mission, continue playing, community pulse, community highlights. Replaces the current home. Depends on Phase 2.
- [x] **Intro video card** (S). API: `/api/auth/intro-video/`
- [x] **Set-a-password notice** (S) for accounts without one.
- [x] **Profile page** (M): rank hero, quick stats, next rewards, achievements, game stats. API: `/api/xp/achievements/`, `/api/games/stats/`

## Phase 4: Games

- [ ] **Games lobby** (M): All / Favorites / New / Popular, continue playing, recent wins. API: `/api/games/`
- [ ] **Game detail page** (S): how it works, recent wins, more games.
- [ ] **Paid games** (S): list with details and download links. API: `/api/games/paid/`
- [ ] **Rollin 3x3 slots** (L): reels, 5 paylines, paytable, history, sound. API: `/api/slots/*`
- [ ] **Rollin Hi-Lo** (L): cards, predictions, cash out, history, rules. API: `/api/hilo/*`
- [ ] **Rollin Rocket** (L): live multiplier, cash out, auto cash out, history. API: `/api/rocket/*`
- [ ] **Plinko** (L): Classic and Free Drop modes, ball physics, risk levels. API: `/api/plinko/*`

## Phase 5: Posts and social

- [ ] **Feed tabs** (S): For You / Connections / Official.
- [ ] **Likes** (S). API: `/api/posts/{id}/like/`
- [ ] **Comments and replies** (M). API: `/api/posts/{id}/comments/`
- [ ] **Create, edit, delete posts** (M): title, images, visibility (public / connections / private).
- [ ] **My posts** (S). API: `/api/posts/my-posts/`
- [ ] **Share a post to chats** (S). API: `/api/posts/{id}/share-to-chats/`
- [ ] **Connections** (L): Discover / Connected / Sent, incoming requests, accept, reject, disconnect, search players and agents. API: `/api/social/connections/*`
- [ ] **Other users' profiles** (M): relationship status, their posts, message button. API: `/api/social/profiles/{id}/`

## Phase 6: Chat

- [ ] **Player-to-player messages** (S). API: `/api/rooms/direct/player/start/`
- [ ] **Message requests** (M): list, accept, reject. API: `/api/rooms/message-requests/`
- [ ] **Chat list sections** (M): Requests / Chats / Groups, search.
- [ ] **Stories** (L): story row, full-screen viewer, post with caption, delete. API: `/api/stories/`
- [ ] **Shared post cards** (S): the app currently shows the raw `POST_SHARE::{...}` text.

## Phase 7: Information and account

- [ ] **Announcements** (M): list with categories, detail, pinned, read state. API: `/api/announcements/*`
- [ ] **FAQ** (S): categories and featured. API: `/api/faqs/`
- [ ] **Community guidelines, privacy, terms, about** (S)
- [ ] **Event detail and registration** (M): tapping an event currently does nothing. The website's event page is built around one specific giveaway, so confirm it's still wanted. API: `/api/events/*`
- [ ] **Delete account** (S). API: `/api/auth/delete-account/`
- [ ] **Google sign-in** (M): also needs an Android OAuth client set up in Firebase. API: `/api/auth/google-login/`
- [ ] **Email marketing opt-in on register** (S)
- [ ] **Appearance settings** (M): dark / light / system and accent color.
- [ ] **Notification settings** (S): check first whether the website's toggles actually save anything.
- [ ] **Open the right screen from every notification** (M): posts, announcements, connection requests. Only chat is handled today.

## Not planned

- Website's `/events` list: it only shows "Coming soon".
- Pages hidden from the website's menu: VIP, support center, tips, bug reports, suggestions, discussion.
- Web-only pages: app download, email test, bonus redemption test.

## Deferred

- [ ] **Verify reward links with the website** (S): add `/.well-known/assetlinks.json` to `chat-frontend/public/` so scratch and win links tapped in a browser or message open the app. Needs the SHA-256 certificate fingerprint from Play Console → Test and release → App integrity → App signing. Package name: `com.hirollin.community`.
