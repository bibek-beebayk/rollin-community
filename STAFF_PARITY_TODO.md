# Staff parity: what the app is missing from the website

Today staff get one screen in the app ("Staff Control Center"): enter or leave
support stations, see active conversations, chat, and log out. Everything else
below exists only on the website.

Sizes: (S) small, (M) medium, (L) large.

## Phase 1: Fixes and navigation

- [x] **Keep stations held while working** (S, bug): the app never sends the station keep-alive, so the server releases a staff member's stations after 10 minutes unless they are also active on the website. Send it while the app is open. API: `/api/support-rooms/heartbeat/`
- [x] **Fix tapping a notification** (S, bug): for staff it replaces the app's root screen, so logging out afterwards doesn't return to the login screen.
- [x] **Staff navigation** (M): bottom tabs, currently Chats and More. Requests (Phase 3), Home (Phase 4) and Members (Phase 5) add their tabs when built.
- [x] **Settings, FAQ and legal pages for staff** (S): staff can't open them today. Reuse the existing screens.

## Phase 2: Support desk

- [x] **Station bar** (M): waiting count per station, join all, end shift. APIs: `/api/support-rooms/summary/`, `join-all/`, `leave-all/`
- [x] **Take over an inactive station** (S). API: `/api/support-rooms/{id}/take-over/`
- [x] **Chat list filters** (M): All / Mine / Unanswered, search, filter by station, sort (longest waiting, newest, unread first, mine first, unclaimed first, by station).
- [x] **Off-duty view** (S): what is waiting when no station is held.
- [x] **Player info panel in chat** (M): account details and recent requests for the player. APIs: `/api/auth/staff/users/{id}/`, `/api/rewards/requests/`

## Phase 3: Redemption requests

- [x] **Request queue** (M): needs action / pending / approved / completed / rejected, filter by source (login streak, scratch bonus, win bonus, points), search, oldest or newest first. API: `/api/rewards/requests/`
- [x] **Approve, complete or reject** (M): with a staff note and a confirmation step. APIs: `/api/points/redemptions/{id}/`, `/api/rewards/streak/redemptions/{id}/`

## Phase 4: Home dashboard

- [x] **Action needed** (M): pending and approved redemptions, unanswered support chats, how long the oldest has waited. API: `/api/analytics/home-stats/`
- [x] **Community health numbers** (S). Same API.
- [x] **Oldest requests with quick approve** (S): reuses Phase 3.
- [x] **Recent activity feed** (S): filter by type, load more. API: `/api/analytics/recent-activity/`

## Phase 5: Members

- [x] **Member list** (M): search, filters (type, active, verified, logged in, joined, test) and sorting. API: `/api/auth/users/`
- [x] **Member page** (L): account, login streak, rewards summary, requests, internal notes, staff action history. API: `/api/auth/staff/users/{id}/` (`requests/`, `notes/`)
- [x] **Deactivate, reactivate, mark as test user** (S). APIs: `deactivate/`, `reactivate/`, `test-user/`

## Phase 6: Content

- [x] **Post moderation** (M): recent / pinned / hidden / staff tabs, search; hide, restore, pin, unpin, delete. APIs: `/api/posts/staff/`, `/api/posts/{id}/staff-action/`
- [x] **Announcement management** (L): create and edit with cover image, audience, priority, pin and schedule; publish, unpublish, duplicate, delete; read counts. API: `/api/announcements/*`
- [x] **FAQ management** (S): add, edit, delete. API: `/api/faqs/`

## Phase 7: Insights

- [x] **Analytics** (M): visits, registrations, logins and recent events, by period and user type. API: `/api/analytics/dashboard/`
- [x] **Business analytics** (M): payouts per day, signup to first redemption, requests by source, rejection reasons. API: `/api/analytics/business/`
- [x] **Staff activity log** (M): filter by action, staff member and date. API: `/api/staff/activity-log/`

## Not planned

- CSV export of members and the activity log: easier from a computer.
- Events: the website's page only shows "Coming soon".
- Payments: hidden on the website.
- Quick replies, internal chat notes and resolving chats in support chats: the website offers these to agents only.
