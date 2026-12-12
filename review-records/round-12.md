# Round 12 Record — Keystone-OS Design Review

**Revision reviewed:** c21e226 (revision 12)
**Revised revision:** 223fc14 (revision 13, pushed to review-round-7)
**Reviewers:** R1–R5, all reports complete under the compact-output rule.
**Totals: 28 findings (1 Critical, ~9 High); 27 OPTIMAL, 1 FASTER-DESIGN-PROPOSED (editorial simplification, applied).** This round caught real latent design defects, not just patch churn — the strongest round since 8.

## The Critical finding

**R12-R2-1** REFILL_BATCH's declared upper bound (64) exceeded the fixed magazine capacity ([FrameId; 32]) — any domain with ≥4096 free frames would overflow the frames array and break owned==len. Applied: clamp cap lowered to 32 (= the capacity, by construction). (10)

## The High findings

1. **R12-R2-2** `live` had no decrement on the free-to-buddy/edge path — monotonic growth, invariant 5's identity broken at every non-magazine free. Applied: symmetric decrement −2^k at order-k insertion under the domain lock; magazine inserts untouched. (10)
2. **R12-R2-3** the Sub state was missing from invariant 1's classification and invariant 5's owned term — 511 frames per split unclassified. Applied: Sub added to invariant 1; invariant 5's owned term counts Owned plus Sub (owned via the head). (10)
3. **R12-R2-4** the spare PCID's replenishment was unstated — one victim consumed it and a second stolen victim re-entered the steal path inside switch context (the exact hazard the spare exists to prevent). Applied: rotation rule — spare never ordinarily allocatable, next teardown-freed PCID reverts to it, steal only while free, else KErr::Busy; one sentinel victim at a time. (15)
4. **R12-R2-5** the drain was absent from the magazine access list with no trigger/executing-CPU rule — a cross-CPU drain would race the lock-free pop. Applied: drain executes on the owning CPU with preemption disabled, added to the access list. (10)
5. **R12-R1-1** 40's NMI paragraph said "drained by the local kworker" while the actual drain owner is the housekeeping CPU's kworker — a stalled CPU's own kworker is itself stalled, breaking the 1084 ms chain. Applied: sole-owner wording. (40)
6. **R12-R4-3** the spawn abort rollback released the record before unmapping — for read-only Image PTEs the record holds the per-page references, so premature release double-drops. Applied: exit-teardown order (unmap with completed shootdowns → charge undo → record release), VP-25-1 reworded to state_after == state_before including charged counter and read buffer. (25, 92)
7. **R12-R4-4** five SecEvent classes had no writer-side declaration. Applied: the event-write obligations now stand in the owning documents (20 kworker-overrun, 25 verify-fail, 40 task-termination/watchdog-removal/drain-failure/entropy-state, 65's Audit paragraph rewritten to the full thirteen-class set). (20/25/40/80)
8. **R12-R5-1** 80's rebuilt SecEvent/EntropyPool still sat outside any code fence. Applied: EntropyPool in its own fenced block. (80)
9. **R12-R5-2** two round-11 dedup repairs had never landed (30's step-5/invariant-6 pair; 15's pcid/switch_seq pair). Applied: invariant 6 cites step 5; switch_seq cites the pcid field. Patch scripts now assert targets before claiming a repair.
10. **R12-R5-3** 01's opening fence was never closed — the whole file rendered as one code block. Applied: closed after the Milestone enum. (01)

## Notable mediums applied

- **R12-R1-2/R12-R1-3** 20's canonical safe-point list now says task context (user or kernel, including idle); in_idle: bool is a real PerCpu field in 05 with its store/clear rules.
- **R12-R1-4** 20's ve field comment aligned with the every-wake clamp algorithm.
- **R12-R4-5** SecEvent→LogEvent encoding declared in 65 (actor ProcessId + 48 B payload in the 64 B slot, SecEvent class range [64, 128), ts/chain by the write path).
- **R12-R4-1/2** 80's exception records restructured — one eight-field table per record (DRBG, rollback, AC-window, kernel CFI, AS-isolation), stale round-7 duplicate rows deleted, and the discriminator rule stated (risk exception vs pure milestone scope, with the rollback record as the worked example).
- **R12-R5-5** 95 and 80 updated: round records live in-repo under review-records/.
- Dedup/wording: 15's two-threshold policy stated once (parameter table), 52's bounds-check rule referenced from invariant 2, 52's trailing barrier/completion clauses removed, 50's DmaDomain sentence boundary restored, 70's BootRecord branch-always/bits-when-MSR-exists distinction.

## Outcome: Continue

One Critical (a genuine capacity-vs-parameter arithmetic defect present since round 2's REFILL_BATCH derivation) blocks the freeze. The corpus is otherwise converging on the editorial tail: of the 28 findings, 15 were latent design/mechanism defects surfaced by the deep re-reads and 13 were the residual edit-churn class. Round 13 runs against 223fc14.
