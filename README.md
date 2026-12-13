# Emberdeck

**Shared decks, personal memory.** Emberdeck is spaced repetition that
lives entirely in one Gno realm: anyone publishes a deck once, and every
learner gets their own SM-2 schedule over those same cards. No copies,
no account, no server, no coins to study.

> Testnet deployment (Onyx, `onyx-1`): transaction included at height
> 1824993, hash `tJb1rPZRyOKLPCUfmXF6828q+KkqM9FbV8vU4jYSoks=`, path
> `gno.land/r/g1z7pvegdn8h08n7ycpc5zvlq9eyq0ekdqnueny8/emberdeck`,
> gnoweb: https://onyx.testnets.gno.land/r/g1z7pvegdn8h08n7ycpc5zvlq9eyq0ekdqnueny8/emberdeck
>
> **Status, stated plainly:** as of 13 Dec 2026 the package is deployed
> but **not yet enabled**. Gnoweb says "Not Yet Enabled" and the GPAS
> checker was degraded (last pass 2026-12-12T05:11:28Z), so the realm
> cannot be called on testnet until activation. This README does not
> claim a live, callable deployment. Mainnet has not been deployed.

## Why

Flashcard apps lock your memory inside one company's database, and
shared decks are usually *copies*: fork a deck and it stops improving.
Emberdeck separates the two things that were never the same:

- **Cards belong to the deck.** One public deck, edited by its owner,
  improved by suggestions from the people learning it.
- **Schedules belong to the learner.** Your ease factors, intervals,
  lapses and due days are yours alone, computed onchain by a scheduler
  anyone can audit by hand.

Fix a typo and nobody's schedule resets. Follow a deck and nothing is
copied — your progress is created card by card as you review.

## The scheduler

The method is SM-2 (Wozniak, 1987), implemented from scratch in
fixed-point integer arithmetic — no floats anywhere, so every validator
lands on the same due day. `schedule()` is a pure function of
(previous state, grade, day), which is why the tests can walk simulated
years of reviews in milliseconds.

- Grade **0–5**: 5 perfect recall, 3 barely passed, below 3 failed.
- Ease factor ×100, starting at 2.50, caged to **1.30–2.80**, moved by
  the SM-2 correction `10 − (5−g)·(8 + (5−g)·2)`:
  grade 5 `+10`, 4 `0`, 3 `−14`, 2 `−32`, 1 `−54`, 0 `−80`.
- Passes step **1 day → 6 days → interval × ease** (rounded, always
  growing, capped at 730 days).
- A failure resets repetitions and brings the card back **today**, the
  way SM-2 repeats a missed item inside the same session. First-sight
  failure is not a lapse; four lapses flag a **leech** — a card worth
  rewriting, not re-grinding.
- Cards that are not due **cannot be crammed early**. Spacing is the point.
- "Today" is the UTC day of the block timestamp. In Gno, `time.Now()`
  reads the execution context's block timestamp, not a node's wall
  clock (verified in the v1.8.1 stdlib source), so the day is consensus.

Exact schedules, asserted in `TestSchedulerTable`:

| Every review graded | Intervals (days) | Ease after |
|---|---|---|
| 5 — perfect | 1, 6, 17, 48 | 2.80 (capped) |
| 4 — correct | 1, 6, 15, 38, 95 | 2.50 |
| 3 — effortful | 1, 6, 12, 23 | 1.94 |

`TestSchedulerInvariants` additionally runs 40 pseudo-random grade
sequences × 300 reviews and asserts the ease never escapes its cage,
passing intervals never shrink, failures always reset and return today,
and due days are always exact.

## Using it (gnoweb, no frontend needed)

The realm renders its own Markdown pages and exposes friendly actions:

| Page | What you see |
|---|---|
| *(home)* | All decks, card and learner counts |
| `:deck/<id>` | Cards, and pending suggestions |
| `:study/<id>/<your-address>` | Your due queue, fronts only |
| `:stats/<id>/<your-address>` | 7-day forecast, mastery, retention, leeches |
| `:help` | The grading scale |

Actions: `CreateDeck`, `AddCard`, `EditCard`, `DeleteCard`,
`DeleteDeck`, `FollowDeck`, `SuggestCard`, `ReviewSuggestion`,
`Review` (returns your new schedule in plain words, e.g.
`ease 2.60, reps 1, lapses 0, next in 1 day(s)`).

The due queue is deterministic: overdue and failed cards first (oldest
due day, then card id), then new cards in id order. Card ids are never
reused, so a schedule can never silently point at a different card.

## Design choices and honest limits

- **Everything on a card is public onchain.** There are no private decks
  and this README will not pretend otherwise. Write decks you would pin
  to a tavern wall. Deleting a card or deck removes its text from state.
- **One realm, no dependencies.** 17,229 bytes of Gno, stdlib only
  (`chain`, `strconv`, `strings`, `time`) — deliberately lean, because
  Gno.land storage deposit is per byte and source can never be deleted.
- **Anti-spam limits:** 20 decks per owner, 200 cards per deck, 50
  pending suggestions, bounded title/description/front/back, and user
  text is escaped before rendering so a card cannot break a page.
- **UTC days.** A learner near midnight in Jakarta and one in Berlin
  share a day boundary. Simple, consensus-safe, and stated plainly.
- **No coins, no oracle, no admin.** The realm holds no funds and has no
  privileged key; deck owners control only their own decks.
- Not included, on purpose: images/audio, private decks, FSRS-style
  fitted parameters (they need per-user training data a realm should
  not fake), and a separate frontend — gnoweb is the interface.

## Tests

```sh
cd realm
gno fmt -w ./...
gno lint ./...
gno test . -v
```

Four tests, all passing with Gno v1.8.1: the scheduler table above,
scheduler invariants, a full two-learner deck flow (authorship guards,
suggestion approve/reject, independent schedules on one deck, no
cramming, forecast, deletion and id non-reuse), and limits/escaping.
Crossing wrappers are thin and logic takes the caller address, because a
panic across a realm boundary cannot be recovered in a test — this way
every guard is directly testable.

The module path in `realm/gnomod.toml` is the deployer's address
namespace: `gno.land/r/g1z7pvegdn8h08n7ycpc5zvlq9eyq0ekdqnueny8/emberdeck`.

## Layout

```
realm/emberdeck.gno       the realm (the only deployed source)
realm/emberdeck_test.gno  tests
demo/local-render.sh      honest local run of the real code (not testnet)
```

Built fresh for the Gnome Tavern hackathon. SM-2 is a public method;
this implementation is original. MIT licensed; code published through
Gno.land is also subject to that network's terms.
