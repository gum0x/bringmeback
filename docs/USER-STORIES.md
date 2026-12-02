# User stories: sync between devices

Each story says what a person does, what they should see, and the edge cases around it. Every
expected behaviour names the test that covers it (`file › test name`, in `test/`). A behaviour with
no test is listed under **Not covered yet** at the end of its section, never left out.

How to keep this file up to date is in [CLAUDE.md](../CLAUDE.md). [SYNC.md](SYNC.md) explains the
mechanics behind these stories.

Status: **covered** (a test checks it), **known limit** (by design, a test pins it down),
**gap** (wrong or untested today; say what would fix it).

---

## P · Pairing

**P1. I put my phone in the same group as my desktop.** I show the code (or QR) on one device and
enter it on the other. Both show the same group fingerprint.

| Case | Expected | Status |
| --- | --- | --- |
| P1.1 Code read on the other device | Same keys, same fingerprint | covered: `pairing_test › a code read on another device gives the same keys` |
| P1.2 Mistyped or garbled code | Refused with a message, nothing changes | covered: `pairing_test › bad codes are rejected` |
| P1.3 Join with **Start empty** | This device's tasks are deleted first, then it gets the group's | covered: `sync_problems_test › joining with a clean slate` |
| P1.4 Device from another group | Never heard, never connects | covered: `signalling_test › ignores other groups, junk, duplicates and old messages`, `peer_test › another group, another prologue or another device never connects`, `noise_test › a device from another group is rejected` |
| P1.5 I leave the group | The others see it go offline at once | covered: `sync_cubit_test › paired devices with live sync on see each other online, and not once one leaves` |

## D · Finding my other devices

**D1. I open the app on two devices and they find each other**, with **Find my devices online** on,
through the Nostr relays.

| Case | Expected | Status |
| --- | --- | --- |
| D1.1 Both open, sync on | Each lists the other as online, then connected | covered: `sync_cubit_test › paired devices with live sync on see each other online…` |
| D1.2 Sync off on a device | Nothing is sent to any relay | covered: same test |
| D1.3 Both missed each other's announce | Found on the next 30 s round, by the one more announce after connecting | covered: `sync_conflicts_test › devices that missed each other's announce still find each other and sync` |
| D1.4 A device opens later than the other | The one already open answers its announce | covered: `signalling_test › devices of one group find each other and exchange offers` |

**D2. My desktop stays open for hours while my phone comes and goes.** (The bug of 2026-11-17: the
phone said "No other device online" while the desktop was open.)

| Case | Expected | Status |
| --- | --- | --- |
| D2.1 A relay socket dies without closing (sleep, network change) | Found within about a minute; the relay is reconnected and the device announces again | covered: `signalling_test › a relay that went silent without closing is connected again, and announces again`, `sync_cubit_test › a device whose relay socket died silently is found again…` |
| D2.2 The phone goes to the background without a bye | It stops counting as online after twelve rounds (about 6 minutes), and its "isn't syncing" warning goes with it; until then the desktop sends a safety announce every 5 minutes | covered: `sync_cubit_test › a device that left without a bye stops counting as online after a few rounds` |
| D2.5 The desktop sleeps with the app in front, and wakes | It reconnects to the relays and announces at once, on the first round after waking | covered: `sync_cubit_test › a computer that wakes from sleep reconnects and announces at once` |
| D2.6 A device switches network (Wi-Fi to mobile data, another Wi-Fi) | The web app reconnects when the browser says it is online again, and finds the other device at once | covered: `sync_cubit_test › a device whose network comes back reconnects and finds the other at once` (Safari and Brave's `online` event not checked on a device) |
| D2.3 The phone comes back after 20 s or more hidden | It reconnects to the relays at once | covered: `sync_problems_test › coming back after a long break reconnects at once` |
| D2.4 Back after less than 20 s | Only compares changes again, keeps its links | covered: same test |

**D3. A relay misbehaves.**

| Case | Expected | Status |
| --- | --- | --- |
| D3.1 One relay drops the connection | Reconnected with backoff (1 s, doubling, up to 1 min) and announces again | covered: `signalling_test › reconnects after the relay drops and announces again` |
| D3.2 No relay reachable | "Can't reach the relays" after 10 s | covered: `sync_problems_test › no relay reachable is reported after the grace period` |
| D3.3 A relay accepts the connection but refuses or drops our messages | The Devices page lists each relay: not connected, passes messages on, or not passing them on, plus the reason the relay gave, when this device's own messages last came back and when a message from another device last arrived through it | covered: `signalling_test › shows which relays pass messages on, and why one refuses them`, `signalling_test › notes when each relay last carried a message from another device` |
| D3.5 A relay's spam filter stops passing on a key's events to others after many of them (suspected on 2026-11-18: each device saw its own messages come back but not the other's) | Events are signed with a new throwaway key every 30 s round, so no key lasts long | covered: `signalling_test › signs with a new throwaway key on every relay check` (the relay behaviour itself is unconfirmed) |
| D3.6 A relay rate-limits us (2026-11-18: damus answered "rate-limited: you are noting too much" and stopped passing the desktop's messages on) | Announces only on events (open, relay reconnect, back to the front, Sync now, wake, network back), once more on the next round, then a safety announce every 10 min alone or 5 min while a device is online but not connected | covered: `sync_cubit_test › announces on events, not every round, and again at once after Sync now` (the relays' actual limits are unknown) |
| D3.7 A relay was unreachable when the app reconnected (2026-11-20: the desktop couldn't reach nos.lol; after waking it stayed off every relay for hours, still listing damus and primal as connected with "your messages came back 19 h ago", while the phone said "No other device online") | Closing the old relay connections is never waited for, so the reconnect after sleep, a network change, coming back to the front or Sync now always goes ahead; a stop that hangs anyway is given up after 3 s | covered: `sync_cubit_test › D3.7 a relay that was unreachable doesn't stop the reconnect after a network change` (reproduces the report; the hanging close was also checked in Chromium with web_socket_channel 3.0.3) |
| D3.8 Devices don't find each other and it isn't clear why | The Devices page shows the sync step (closing old connections, connecting to relays, waiting for a device, setting up a link, in sync) and a sync log to copy and share: relay connects, failures and drops with the reason, subscriptions, every event published and heard (kind, short device and session ids, which relay), links, retries and uncaught errors with their stack. Builds that aren't releases also show the step in the sync icon's tooltip | covered: same test checks the step and the log lines |
| D3.4 A relay sends junk, duplicates or replays | Dropped without a reply | covered: `signalling_test › ignores other groups, junk, duplicates and old messages` |

**D5. My devices' clocks don't agree.**

| Case | Expected | Status |
| --- | --- | --- |
| D5.1 Up to 2 minutes apart, either way | Found as usual | covered: `sync_stories_test › D5.1 …`, `signalling_test › hears a device whose clock is a minute behind` |
| D5.2 More than 2 minutes apart | Not found: every signal is refused as too old or too far ahead | known limit: `sync_stories_test › D5.2 …` |

Not covered yet:
- D5.2 has no message on the Devices page. A gap: the app could compare its clock with the server's
  `Date` header and warn.
- Devices never open at the same time never find each other: relays don't store signals. A gap,
  tracked as a separate feature (sync through stored Nostr events).

## L · The direct link

| Case | Expected | Status |
| --- | --- | --- |
| L1 The link drops | The initiator tries again after 5 s, doubling up to 5 min | covered: `sync_cubit_test › online devices connect directly, and reconnect after the link drops` |
| L2 Only one device makes the offer | One link, never two crossed ones | covered: same test |
| L3 Other device on another sync version | Refused, and the message says which device to update | covered: `sync_problems_test › versions` |
| L4 A tampered or garbled message | The link closes, nothing changes | covered: `peer_test › a tampered message closes the link`, `doc_sync_test › a device that sends garbage loses its link and changes nothing` |
| L5 Safari delivers channel messages out of order | Put back in order | covered: `sync_problems_test › Reorder` |
| L6 No direct connection possible (different networks, WebRTC blocked) | "No direct connection within N seconds" | covered: `peer_test › a link that never opens gives up`, `sync_problems_test › a dropped link shows as a problem until it connects again` |
| L7 Two devices can't connect but both reach a third | Changes pass through the third | covered: `sync_conflicts_test › a change reaches a device through another one when the two can't connect` |

## C · My tasks after syncing

| Case | Expected | Status |
| --- | --- | --- |
| C1 Edits on both while apart | Both kept; the later write to the same field wins on both devices | covered: `doc_sync_test › connected devices exchange what the other is missing…`, `task_document_test › two devices converge after exchanging changes` |
| C2 Sync now pressed several times while nothing gets through | Applied once when it does, nothing duplicated | covered: `sync_conflicts_test › Two resyncs while the devices are out of sync` |
| C3 Sync now with sync off, or with nobody online | Nothing sent / looks again | covered: `sync_conflicts_test › Sync now with sync off does nothing, and with nobody online looks again` |
| C4 Same task checked off on both | Done once, at the later time; the next task has one timer running | covered: `sync_conflicts_test › Closing the same task on two linked devices that are out of sync` |
| C5 Checked off on one, new task on top on the other | Only the new task runs | covered: `sync_conflicts_test › one device checks it off, the other writes a new task on top…` |
| C6 Pomodoro on a task | Picks up where it was on the other device | covered: `focus_resume_test › syncs with the task to another device` |
| C7 A device writes fields of the wrong type | Read as defaults, nothing breaks | covered: `doc_sync_test › fields of the wrong type, which only a bad device could write, read as defaults` |

Not covered yet:
- The current task isn't running after a merge (one device paused, the other started a task below):
  the lower task keeps running. A gap, described in SYNC.md.

## T · Tearing off the note

**T1. I tear off yesterday's note on one device; my other devices should not ask me again.**

| Case | Expected | Status |
| --- | --- | --- |
| T1.1 Both devices connected | The other device's note clears at once; no "A new day" prompt | covered: `sync_stories_test › T1.1 …` |
| T1.2 Devices apart when I tear off | The other still shows the old note and asks to tear it off, until they sync; then it clears | covered: `sync_stories_test › T1.2 …` |
| T1.3 I keep using the old note on the other device meanwhile | Nothing is lost: check-offs count on yesterday's note, new tasks land on today's | covered: `task_document_test › a device that missed the tear-off keeps working on the old note…` |
| T1.4 I tear off on both devices while apart | One note in History, each task written again once | covered: `task_document_test › a note torn off on both devices while apart is kept once…` |
| T1.5 One device writes a task again, the other lets it go | Written again wins, on both | covered: `sync_stories_test › T1.5 …` |

Not covered yet:
- T1.4 when the copy to remove was already checked off: both copies stay. A gap; rare.
- No warning on the device that is out of sync before it shows "A new day". A gap: needs the
  stored version signal (see the Signal CRDT version over Nostr design).

## W · The web app in several tabs

**W1. I open bringmeback in a second tab of the same browser.** (Found 2026-11-17.) Tabs share
localStorage, so they are one device with one identity, but each would hold its own copy of the
tasks. Before the fix: an edit made in one tab could be taken by the other devices as already
received, and never reach them; tabs overwrote each other's saved copy; and each tab saw the other
as an online device it could never connect to.

| Case | Expected | Status |
| --- | --- | --- |
| W1.1 A second tab opens | It shows "bringmeback is open in another tab" with **Use here**, and runs nothing | covered by hand: two tabs in Chromium (screenshots in the PR) |
| W1.2 **Use here** in the second tab | The app moves there; the first tab reloads into the same message, so it never writes again | covered by hand: same check |
| W1.3 A browser without Web Locks, or a page not on https or localhost | The app runs in every tab, as before (the old problems remain there) | known limit |

Not covered yet:
- No automated test: Web Locks don't exist under `flutter test`. A gap: an integration test in
  `integration_test/` with two browser tabs would cover W1.1 and W1.2.

## G · Goals split into steps

**G1. I write a goal as a task and split it into steps in its details**, with checklist items
(`- [ ] step`) and links, then check the steps off as I go. (Asked for 2026-12-02: tasks become
goals, with smaller tasks inside each goal's description.)

| Case | Expected | Status |
| --- | --- | --- |
| G1.1 I write steps and a link in the details | Steps show as checkboxes, the link as its label; checking a step changes the details, not the task | covered: `note_test › details show checklist items to check off, and links` |
| G1.2 A goal waiting its turn | Shows its first three lines and "+N more · X of Y steps done"; the current or selected one shows them all | covered: `note_test › a task waiting its turn shows its first steps and how many are done` |
| G1.3 I check a step off on my phone | The desktop shows it checked after they sync | covered: `task_document_test › G1.3 a step checked off on one device reaches the other` |
| G1.4 I check off different steps on two devices while apart | Both end up the same, but the details are one field, so only the later device's check-offs stay | known limit: `task_document_test › G1.4 steps checked off on two devices while apart…` |
| G1.5 A device on an older version | Shows the details as plain text (`- [ ] step`), and can edit them as text | known limit: the format is plain Markdown, by design |
| G1.6 Details written before this change | Read as plain text, as before | covered: `rich_details_test › plain text from before rich details reads as it was written` |
| G1.7 Writing steps | Checklist item turns the line into a step; Enter continues the list, Enter on an empty step ends it | covered: `rich_details_test › writing details` group |

Not covered yet:
- G1.4 could keep both check-offs if each step were its own field (or the details a CRDT text). A
  gap, worth it if steps are often checked off on two devices while apart.
- Opening a link on a real phone (Android, iOS) is not checked; only the web build was tried.

## S · Security and privacy

| Case | Expected | Status |
| --- | --- | --- |
| S1 What relays see | Only sealed content under the topic, signed by a throwaway key | covered: `signalling_test › relays see only sealed content under the topic, signed by a throwaway key` |
| S2 Sealed payloads | Open only with the same key and context | covered: `pairing_test › sealed payloads open only with the same key and context` |
| S3 Replays older than 2 minutes | Dropped | covered: `signalling_test › ignores other groups, junk, duplicates and old messages` |
| S4 Oversized relay messages | Dropped before parsing | covered: same test (64 KiB limit in `Signalling`) |
| S5 A paired device writes a `javascript:`, `file:` or other link into task details | Shown as text, never opened; only http, https and mailto links open | covered: `rich_details_test › only web and mail links open; anything else stays text` |
