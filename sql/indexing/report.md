# Queries and Indexes

## Queries

| # | Question | 1 row = |
| --- | --- | --- |
| Q1 | Free slots and places per center and day for a given exam type, category and city | center × day |
| Q2 | Candidate's stage in each category and eligibility for the practical exam on a date | candidate × category |
| Q3 | Pass rate, average errors and no-show rate per center, category and month | center × category × month |
| Q4 | Revenue by category + exam type and how fast candidates pay after registering | category × exam type |
| Q5 | Days in each center with the most errors and the highest fail rate | center × exam day |
| Q6 | Active registrations that are still unpaid | one unpaid active registration |

**Data:** `registrations` 57 236 rows (57 235 from the seed plus test registration 57236 from the transaction tests), `payment` 54 078, `attempt` 48 553, `time_slot` 46 233.
**Workload:** Q1, Q2, Q6 run often and select a small slice; Q3–Q5 are periodic reports over wide date ranges.
Inserts into `registrations` and `payment` are frequent, so each index has a write cost.

## Indexes

| Index | Query | Columns |
| --- | --- | --- |
| I1 `time_slot_center_type_cat_start_idx` | Q1 | `time_slot (center_id, exam_type, category_code, starts_at)` |
| I2 `registrations_slot_active_idx` | Q1 | `registrations (slot_id) WHERE status != 'cancelled'` |
| I3 `registrations_candidate_idx` | Q2 | `registrations (candidate_id)` |
| I4 `time_slot_type_start_idx` | Q3 | `time_slot (exam_type, starts_at)` |
| I5 `payment_paid_at` | Q4 | `payment (paid_at) WHERE paid_at IS NOT NULL` |
| I6 `lot_starts_at` | Q5 | `time_slot (starts_at)` |
| I7 `idx_registrations_slot_id` | Q5 | `registrations (slot_id)` |
| I8 `registrations_active_slot` | Q6 | `registrations (slot_id, candidate_id) WHERE status = 'active'` |
| I9 `payment_reg_id_paid` | Q6 | `payment (reg_id) WHERE paid_at IS NOT NULL` |

## Results

Measured on the current schema (PostgreSQL 18.6) with `measure_1-3.sql` and `measure_4-6.sql`: `ANALYZE`, then one
`EXPLAIN (ANALYZE, BUFFERS)` run of each query; time is its `Execution Time`, buffers are the shared buffers of the
top plan node. Each part was measured with only its own indexes. Plans are in `plans/`, query outputs in `results/`.

| Query | Time (ms) | Buffers | Main plan change |
| --- | --- | --- | --- |
| Q1 | 11.8 → 0.35 | 862 → 144 | Seq Scan on `time_slot`, `registrations` → I1 (Bitmap Index Scan) + I2 (Index Scan) |
| Q2 | 9.2 → 4.3 | 778 → 306 | Seq Scan on `registrations` → Index Scan on I3 |
| Q3 | 64.2 → 63.0 | 1172 → 1187 | Seq Scan on `time_slot` → Bitmap Index Scan on I4, same 386 heap pages |
| Q4 | 34.4 → 39.3 | 1205 → 1234 | Seq Scan on `payment` → Bitmap Scan on I5 |
| Q5 | 28.6 → 32.8 | 1176 → 1183 | Seq Scan on `time_slot` → Bitmap Scan on I6 |
| Q6 | 15.9 → 13.1 | 3355 → 3329 | Seq Scan on `registrations` → Bitmap Scan on I8; I9 not used |

Results of all queries with and without indexes are the same (`diff` of `results/before_*` and `results/after_*` is empty).

**Q1.** Without indexes all 46 233 slots were read to find 198. With I1 and I2 only the slots of 3 Kyiv centers
and their registrations are read: 6× fewer buffers, ~34× faster.

**Q2.** Without I3 all 57 236 registrations were read to find 6. Now the slowest part is the certificate `EXISTS`
checks (266 of 306 buffers): `medical_certificate` and `training_certificate` have no index on `candidate_id`.

**Q3, Q4, Q5.** Wide date ranges: matching rows are on almost every heap page, so the index adds reads
instead of saving them: buffers grow slightly and time does not improve (Q3 −2%, Q4 +14%, Q5 +15%, one run each).

**Q6.** I8 cut the `registrations` scan from 3.2 ms to 0.6 ms. `payment` is still read fully (~4.2–4.6 ms).

## Index sizes

| Index | Bytes | % of table |
| --- | ---: | ---: |
| I1 | 1 589 248 | 50.3% |
| I2 | 1 114 112 | 28.7% |
| I3 | 770 048 | 19.8% |
| I4 | 385 024 | 12.2% |
| I5 | 1 220 608 | 43.2% |
| I6 | 360 448 | 11.4% |
| I7 | 1 187 840 | 30.6% |
| I8 | 49 152 | 1.3% |
| I9 | 1 228 800 | 43.5% |

## Decision

Keep I1, I2, I3, I8 (3 522 560 bytes in total): they speed up the frequent queries Q1 and Q2 and remove the
full `registrations` scan in Q6 with a very small index. Reject I4, I5, I6 (no gain on wide reports),
I7 (no gain, duplicates the leading column of I2) and I9 (not used by the planner).
