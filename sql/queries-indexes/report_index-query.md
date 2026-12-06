# Queries, Indexes

## 1. Business queries

| #   | Question                                                                                              | 1 row =                        |
| --- | ----------------------------------------------------------------------------------------------------- | ------------------------------ |
| Q1  | Which category + exam type brings the most revenue, and how fast do candidates pay after registering? | (category, exam type) pair     |
| Q2  | Which days in each center had the most errors and the highest fail rate?                              | (center, exam day) pair        |
| Q3  | Which active registrations are still unpaid?                                                          | one unpaid active registration |

## 2. Performance

**Data:** `payment` 54078 rows (2826240 B), `registrations` — 57235 rows (3883008 B), `time_slot` — 46233 rows (3162112 B), `attempt` — 48553 rows (2555904 B).
**Workload:** Q3 runs daily and selects a small slice (1287 `active` out of 57235 registrations, ~2.2%); Q1/Q2 are periodic reports; inserts into `registrations` and `payment` are frequent, so each index has a write cost.

| Index                       | Columns                                                         | Query |
| --------------------------- | --------------------------------------------------------------- | ----- |
| `payment_paid_at`           | `payment (paid_at) WHERE paid_at IS NOT NULL`                   | Q1    |
| `lot_starts_at`             | `time_slot (starts_at)`                                         | Q2    |
| `idx_registrations_slot_id` | `registrations (slot_id)`                                       | Q2    |
| `registrations_active_slot` | `registrations (slot_id, candidate_id) WHERE status = 'active'` | Q3    |
| `payment_reg_id_paid`       | `payment (reg_id) WHERE paid_at IS NOT NULL`                    | Q3    |

**Before / after** :

| Query | Scan before / after                                                                                                                          | Buffers before / after | Time before / after  | Same result?     |
| ----- | -------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | -------------------- | ---------------- |
| Q1    | Seq Scan (`payment`, `registrations`, `time_slot`) -> Bitmap Scan (`payment_paid_at`) + Seq Scan (`registrations`, `time_slot` )1205 -> 1234 | 18.44 ms -> 18.88 ms   | Yes (diff empty)     |
| Q2    | Seq Scan (`time_slot`, `registrations`, `attempt`) -> Bitmap Scan (`lot_starts_at`) + Seq Scan (`registrations`, `attempt`)                  | 1176 -> 1183           | 18.36 ms -> 18.52 ms | Yes (diff empty) |
| Q3    | Seq Scan (`registrations`, `payment`) + Hash Right Join -> Bitmap Scan (`registrations_active_slot`) + Seq Scan (`payment`)                  | 3347 -> 3321           | 7.58 ms -> 7.67 ms   | Yes (diff empty) |

**Index size** (from `execution.sql`, `pg_relation_size`):

| Index                       | Size (bytes) | Table size (bytes) | Index / table |
| --------------------------- | -----------: | -----------------: | ------------: |
| `payment_paid_at`           |      1220608 |            2826240 |         43.2% |
| `lot_starts_at`             |       360448 |            3162112 |         11.4% |
| `idx_registrations_slot_id` |      1187840 |            3883008 |         30.6% |
| `registrations_active_slot` |        49152 |            3883008 |          1.3% |
| `payment_reg_id_paid`       |      1228800 |            2826240 |         43.5% |

**Decision:** Keep only `registrations_active_slot` (49152 B, 1.3% of `registrations`): it cut the `registrations` scan from 1.61 ms to 0.40 ms. Reject `payment_paid_at`, `lot_starts_at` , `idx_registrations_slot_id` , and `payment_reg_id_paid` : for wide 3-4 month windows, matching rows are scattered across almost every heap page, so Bitmap Heap Scan adds index reads without reducing total time, while adding storage and write overhead on frequent inserts.
