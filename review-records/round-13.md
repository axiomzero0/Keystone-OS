# Round 13 Record — Keystone-OS Design Review

**Revision reviewed:** 223fc14 (revision 13)
**Revised revision:** d181477 (revision 14, pushed to review-round-7)
**Reviewers:** R1–R5, all reports complete under the compact-output rule.
**Totals: 28 findings (0 Critical, 3 High); 26 OPTIMAL, 2 FASTER-DESIGN-PROPOSED (both accepted).** First round with zero Critical and zero design-level unsoundness — the findings were propagation defects of round-12's own fixes plus the last uncovered obligations.

## The three High findings (all propagation, all applied)

1. **R13-R5-1 / R13-R2-1** 15's fault-path text still asserted `O(REFILL_BATCH) <= 64` — the stale bound contradicting the round-12 Critical fix. Applied: `<= 32`, bound named once in 10's refill step.
2. **R13-R5-2** 20's MAX_CRITICAL_SECTION derivation cited "a 64-entry magazine refill" — wrong input feeding the 10 ms figure, the 3× watchdog-threshold argument, and RT-window math. Applied: 32-frame refill (capacity-capped), 10 ms re-confirmed as conservative; the 64-page shootdown batch unchanged.
3. **R13-R5-3** the round-12 record listed only ~16 of 28 finding IDs, leaving R12-R3-3 / R12-R4-6 and eleven more unresolvable. Applied: record amended to all 28 IDs verbatim (see round-12.md's appended list).

## The two faster-design proposals (both accepted)

- **R13-R1-2** blanket −2^k on every order-k insertion breaks `live` on the coalesce path (merged neighbors were already free). Applied as proposed: the crossing rule — `live` changes only when frames cross the identity's sides; whole-block frees −2^k, coalescing frees −1, magazine inserts untouched.
- **R13-R1-6 / R13-R2-5** `KErr::Busy` inside the infallible, interrupts-disabled `context_switch_core` has no handler. Applied as proposed: on a consumed spare the switch completes PCID-less (full-flush CR3 load, no PCID tag) and the victim's PCID is allocated lazily at the next task-context point — no error path inside the core, no unbounded retry.

## Notable mediums applied

- **R13-R2-6** Reclaim (the transient free-in-progress state) added to invariant 1's classification — the same class of repair as R12-R2-3's Sub addition.
- **R13-R1-3 / R13-R2-2** the `live` field comment rebuilt as one clean list (the round-12 splice had doubled the increment).
- **R13-R1-4 / R13-R1-5** 20 gains the schedule-from-idle `in_idle` clear step (the writer-side obligation); 05's comment now names the watchdog NMI as the sole reader (the 10-reader attribution dropped — a halted CPU never advances quiesce_gen).
- **R13-R2-3 / R13-R2-4** 05's full_as comment references 15's parameter table (thresholds stated once); the pcid field restated as slot semantics (occupant rotates) — reconciled with the rotation rule.
- **R13-R3-1** 52's failed-entry rule: the failing check unpins the set and releases the IOVA before the error CQE — a failed entry never enters tx_q, so completion cannot drop pins that were never enqueued.
- **R13-R3-2 / R13-R3-3** the dangling R12-R3-3 citation repointed; BootHw given its Formal Definitions home with the present/Unknown tri-state for the bit-29-gated case.
- **R13-R3-4 / R13-R4-3** the SecEvent encoding assigns `src` (the writer's DocId) and the class byte gets the partition rule ([0,64) general, [64,128) reserved, 80 owns values).
- **R13-R4-1 / R13-R4-2 / R13-R4-4** the last uncovered writers: revoke in 60's grant_revoke (GrantId, epoch, unmapped count), iommu-violation in 50's fault path (domain id, IOVA, device), and 65's four self-written classes (saturation, chain-break, service-failure, ro-wrap) with triggers and payloads.
- **R13-R4-5 / R13-R4-6** VP-25-1's both conjuncts now state_after == state_before including the charged read buffer released (25 states the release point); the 47.3/47.5/48.3/48.1 clause citations reconciled with the R1 deployment gate acknowledged.
- **R13-R5-4 / R13-R5-5 / R13-R5-6** 80's entropy invariant refers to 40 as owner; 60's ordering boilerplate becomes a reference; two injected non-technical lines removed from doc standards.md (flagged as data, not instructions — treated as an integrity defect and repaired).

## Outcome: Continue — freeze assessment next

Zero Critical, zero design-level unsoundness, all three Highs were round-12 propagation artifacts, and the faster-design votes were both clean simplifications. Finding-count trend: 36 → 24 → 28 → 28, but severity trend: 3 High/0 Crit (r10) → 3/0 (r11) → 9/1 (r12, latent defects) → 3/0 (r13, pure propagation). Round 14 runs as the verification-only round against d181477: every invariant/obligation checked against its enforcement row in 92, every 92 predicate re-checked against component text, with the goal of zero findings — the freeze criterion per 95.

## Ids restored round 14 (R14-C-3)

R13-R1-1: 20's lock-order text — the O(REFILL_BATCH) <= 64 bound propagated from the R12-R2-1 Critical fix; corrected to 32 with the cap attributed to 10's magazine capacity. Applied.
