# Queries, Indexes

## 1. Business queries

| # | Question | 1 row = |
| Q1 | Which category + exam type brings the most revenue, and how fast do candidates pay after registering? | (category, exam type) pair |
| Q2 | Which days in each center had the most errors and the highest fail rate? | (center, exam day) pair |
| Q3 | Which active registrations are still unpaid? | one unpaid active registration |

## 2. Performance

**Data:** rows in `payment` `TODO`, `registrations` `TODO`, `time_slot` `TODO`, `attempt` `TODO`.
**Workload:** Q3 runs daily and selects few rows; Q1/Q2 are rare reports; inserts into `registrations` and `payment` are frequent, so each index has a write cost.

| Index                       | Columns                                                         | Query |
| --------------------------- | --------------------------------------------------------------- | ----- |
| `payment_paid_at`           | `payment (paid_at) WHERE paid_at IS NOT NULL`                   | Q1    |
| `lot_starts_at`             | `time_slot (starts_at)`                                         | Q2    |
| `idx_registrations_slot_id` | `registrations (slot_id)`                                       | Q2    |
| `registrations_active_slot` | `registrations (slot_id, candidate_id) WHERE status = 'active'` | Q3    |
| `payment_reg_id_paid`       | `payment (reg_id) WHERE paid_at IS NOT NULL`                    | Q3    |

**Before / after** (same data, same parameters, only the index changes):

| Query | Scan before / after | Buffers before / after | Time before / after | Same result? |
| ----- | ------------------- | ---------------------- | ------------------- | ------------ |
|       |                     |                        |                     |              |
|       |                     |                        |                     |              |

**Index size** (from the first block of `execution.sql`, `pg_relation_size`):

| Index                       | Size (bytes) | Table size (bytes) | Index / table |
| --------------------------- | -----------: | -----------------: | ------------: |
| `payment_paid_at`           |              |                    |               |
| `lot_starts_at`             |              |                    |               |
| `idx_registrations_slot_id` |              |                    |               |
| `registrations_active_slot` |              |                    |               |
| `payment_reg_id_paid`       |              |                    |               |

**Decision:** — which indexes we keep or reject and why.
