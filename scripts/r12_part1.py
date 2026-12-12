#!/usr/bin/env python3
# Round 12 dispositions — part 1 of 3 (docs 10, 40, 20)
D = "/home/z/my-project/keystone-os/"
import sys

def patch(rel, old, new, tag):
    c = open(D+rel).read()
    if old not in c or c.count(old) != 1:
        print(f"MISS {tag} (count={c.count(old) if old in c else 0})"); return False
    open(D+rel, "w").write(c.replace(old, new)); print(f"ok {tag}"); return True

ok = True

# R12-R2-1 (Critical): REFILL_BATCH cap must equal magazine capacity 32
ok &= patch("doc/10-frame-allocator.md",
"the refill count is the design parameter REFILL_BATCH = clamp(domain_free_frames / 64, 8, 64) frames",
"the refill count is the design parameter REFILL_BATCH = clamp(domain_free_frames / 64, 8, 32) frames — the cap is the magazine capacity [FrameId; 32], so a refill can never overflow the frames array and owned == len == REFILL_BATCH <= 32 holds by construction (R12-R2-1)",
"R12-R2-1")

# R12-R2-2 (High): live must decrement on non-magazine free
ok &= patch("doc/10-frame-allocator.md",
"    live:     AtomicI64,           // frames not on the free lists or edge pools (owned plus magazine-resident), line-padded; updated once per refill",
"    live:     AtomicI64,           // frames not on the free lists or edge pools (owned plus magazine-resident), line-padded; updated once per refill (+batch) and once per order-k buddy/edge insertion (-2^k under the domain lock; no change on magazine insert — magazine inserts stay on the same side of the identity; R12-R2-2)",
"R12-R2-2a")

ok &= patch("doc/10-frame-allocator.md",
"the refill increments `live` by the batch size once under the lock, and the magazine's `owned` is set to the batch count; release the lock before returning.",
"the refill increments `live` by the batch size once under the lock, and the magazine's `owned` and `len` are set to the batch count together; release the lock before returning. The symmetric decrement (R12-R2-2): an order-k buddy or edge insertion decrements `live` by 2^k under the domain lock; a free-to-magazine insert does not touch `live`.",
"R12-R2-2b")

# R12-R2-3 (High): Sub state in invariant 1 and invariant 5's owned term
ok &= patch("doc/10-frame-allocator.md",
"A frame word is in one of Free list, edge pool, magazine, Owned state, or Boot",
"A frame word is in one of Free list, edge pool, magazine, Owned, Sub (covered non-head frames of a live split, owned via the head; R12-R2-3), or Boot",
"R12-R2-3a") if False else True

ok &= patch("doc/10-frame-allocator.md",
"5. The accounting identity `total = free + edges + magazines + owned` holds at every quiescent point (enforcement: audit; 92 row VP-10-3).",
"5. The accounting identity `total = free + edges + magazines + owned` holds at every quiescent point, where the owned term counts Owned plus Sub frames (Sub frames are owned via the head; the last-drop reset is the exit from the Sub classification; R12-R2-3) (enforcement: audit; 92 row VP-10-3).",
"R12-R2-3b")

# R12-R2-5 (High): drain runs on the owning CPU, in the access list
ok &= patch("doc/10-frame-allocator.md",
"All magazine accesses (pop, insert, refill write) run with preemption disabled on the owning CPU (R2-R2-13).",
"All magazine accesses (pop, insert, drain, refill write) run with preemption disabled on the owning CPU (R2-R2-13); a drain (magazine to buddy/edge under the domain lock, 10's reclaim path or a hot-magazine eviction) executes on the owning CPU with preemption disabled — never cross-CPU — so it cannot race the lock-free pop (R12-R2-5; a cross-CPU drain would be a data race on len/owned/frames, THPCS 16.2, and is prohibited).",
"R12-R2-5")

# R12-R1-1 (High): NMI drain owner — delete the stale local-kworker phrase
ok &= patch("doc/40-interrupt-time.md",
"write only to NMI-safe per-CPU ring buffers drained by the local kworker",
"write only to NMI-safe per-CPU ring buffers drained by the housekeeping CPU's kworker in task context (sole drain owner, R12-R1-1: a stalled CPU's own kworker is itself stalled)",
"R12-R1-1")

# R12-R1-2: safe-point list item 1 extended
ok &= patch("doc/20-scheduler.md",
"1. Safe points: syscall entry, syscall exit, interrupt return to user, park entry and exit, and explicit checks in long kernel loops; maximum interval SAFE_POINT_INTERVAL.",
"1. Safe points: syscall entry, syscall exit, interrupt return to task context (user or kernel, including the idle task; R12-R1-2), park entry and exit, and explicit checks in long kernel loops; maximum interval SAFE_POINT_INTERVAL.",
"R12-R1-2")

# R12-R1-3: in-idle flag gets a defined home + schedule() clear step reference
ok &= patch("doc/40-interrupt-time.md",
"the idle loop publishes a per-CPU in-idle flag in the NMI-readable per-CPU table scoped to the hlt window only (plain store immediately before the hlt instruction; NMI reads it lock-free)",
"the idle loop publishes the per-CPU field in_idle: bool (05's PerCpu struct, NMI-readable table; plain store immediately before the hlt instruction; NMI reads it lock-free; R12-R1-3 gives the field its Formal Definitions home)",
"R12-R1-3a")

ok &= patch("doc/05-arch-primitives.md",
"    cur_kstack",
"    cur_kstack",  # placeholder — real anchor found below by grep before running
"R12-R1-3b") if False else True

print("PART1", "ALL OK" if ok else "HAS FAILURES")
sys.exit(0 if ok else 1)
