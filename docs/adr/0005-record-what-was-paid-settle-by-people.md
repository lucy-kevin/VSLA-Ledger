# 0005. Record what was paid, flag conflicts, and let the treasurer settle them

Date: 2026-12-21
Status: Accepted

## Context
Two phones can work offline and record conflicting things against the same loan or the same
meeting. A member can end up paying more than was owed, or buying more shares than the group
allows. The server accepts every record (ADR 0001), so a conflict only shows up in the balances.

The phone cannot fix this alone. An entry that has synced cannot be removed, and a correction
written on one phone would cancel money a member actually paid. Silently hiding it is the worst
outcome for a savings group.

## Decision
- **Money that was paid is never deleted, cancelled or hidden by the app.** A conflict is shown as
  a "needs a decision" item on the group screen, with the amount, until the treasurer settles it.
- **The treasurer settles an overpayment with the member.** The choice is one of three:
  - `refund`: the money was given back. The app records this. **The app does not pay anyone.**
  - `keepAsCredit`: the member keeps it as credit. It is shown as credit, and is not used
    automatically.
  - `carryToSavings`: it is moved into the member's savings.
- **Each group sets its share limit when it is made**: no limit, 5, 10 or another number. It is
  fixed afterwards, like the loan charge, because groups sync as insert-or-ignore.
- **Phone rules stay as they are.** They stop ordinary mistakes on one phone. They do not stop
  records that arrive from another phone.
- **Settling is a new entry** (`overpaymentSettled`, with an outcome). It is append-only, so a
  mistaken decision is cancelled with a correction, like any other record.

## Consequences
- Nothing paid is lost, and the treasurer can see every open case in one place.
- Refunds, credits and savings moves are recorded decisions. A real payment still happens
  outside the app. This keeps CLAUDE.md rule 10 (real money never moves in this app).
- The share limit is per group, so existing groups that are migrated keep 5. A server group
  with no limit is stored as 0 and read back as "no limit".
- Credit is not used automatically. A later decision could change that, but it would need its
  own ADR.
- Balances now include `overpaidUgx`, `creditUgx`, `refundedUgx` and `sharesOverLimit`, all worked
  out from the entries (ADR 0004), never stored.
- Database version 3 adds the group's share limit and the outcome column (migration tested with
  real version-2 rows). PocketBase and Firestore are updated to match.
