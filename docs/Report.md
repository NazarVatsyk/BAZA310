# Team Project Report Outline

## Team and scenario

List the practical group, team members, selected scenario, user, starting conditions, and final outcome.
Explain scope boundaries and alternatives or errors.

| Group | Team members | Selected scenario | User | Starting conditions | Final outcome |
| Baza310 | Nazar Vatsyk, Oleksandr Valchuk, Oleksandr Herhert, Pavlo Demchuk | 05 Сервісний центр МВС Driving test appointment | MVS service centre administator |

## Sources and assumptions

List the sources used, the facts they support, and the date you consulted them.
Separate simplified rules and workload assumptions from sourced facts.

## Model and business rules

Include the model diagram and explain table purpose, relationships, keys, constraints, and normalization decisions.
Map at least three business rules to their enforcement mechanisms and checks.

## Setup and process demonstration

Point to the setup instructions and execution order. Show the successful process and at least two alternative
or error cases with expected and observed results. Map at least four business questions to executable queries.

## Transaction and concurrency

Three transactions cover the life of a registration. Each one changes several tables or rows that must
change together, so each runs as `BEGIN ... COMMIT` with the key row locked first (`SELECT ... FOR UPDATE`).
The checks are written as CTEs. If any check fails, the data-modifying statement changes 0 rows and nothing is saved.

| File | Transaction | Changes that must succeed together |
|---|---|---|
| `sql/transactions/registration.sql` | Candidate books a slot | `time_slot.capacity - 1` and a new row in `registrations` |
| `sql/transactions/cancel.sql` | Candidate cancels a registration | delete the row in `payment`, delete the row in `registrations`, `time_slot.capacity + 1` |
| `sql/transactions/attempt.sql` | Registration becomes an exam attempt | new row in `attempt` and `registrations.status = 'finished'` |

Tests: `sql/transactions/tests.sql` (6 cases with Setup SQL, Expected result, Operation and Assertion SQL
`actual / expected / pass`). The concurrent case also uses `sql/transactions/observe.sql`.

### Rules checked inside the transactions

| Transaction | Rule | How it is checked | Fails when |
|---|---|---|---|
| registration | The slot has a free place | `capacity > 0` in CTE `new_slot` | capacity is 0 |
| registration | Candidate is old enough for the category | `c.age >= k.min_age` in `upd` (tables `candidates`, `category`) | candidate is younger than the category minimum |
| registration | Limit of registrations per calendar month | CTE `month_count`, condition `n_reg <= 4` | the candidate already has more than 4 registrations in this month |
| registration | At least 10 days between exams | CTE `too_close`, condition `n_close = 0` | an active or finished registration is within 10 days of the new slot |
| cancel | Only an active registration, before the slot starts | `status = 'active'` and `starts_at > now()` in CTE `target` | registration is finished, cancelled or the slot has started |
| attempt | Registration is active (not cancelled) | `status = 'active'` in CTE `reg` | registration is cancelled, finished or ignored |
| attempt | Valid medical certificate on the exam date | CTE `medical` | certificate is missing or expired |
| attempt | Training certificate (driving school) for this category and exam type, valid on the exam date | CTE `training` | certificate is missing or expired |
| attempt | The registration is paid | CTE `paid` | no payment row |

Sources and assumptions: the 10-day interval follows the МВС guidance on e-booking
(https://hsc.gov.ua/2026/06/23/zapis-na-ispiti-v-servisnih-tsentrah-mvs-shho-varto-znati-pro-obmezhennya-v-sistemi-e-zapisu/).
The monthly limit is our simplification based on the same page, which names four
registrations per month; the month limit in `registration.sql` is a fixed calendar month (December 2026).

### Results

| Case | Transaction | Situation | State after |
|---|---|---|---|
| 1 | registration | all checks pass | 1 new registration, capacity 1 -> 0 |
| 2 | registration | another registration of the candidate within 10 days of the slot | 0 rows inserted, capacity unchanged |
| 3 | cancel | active paid registration, slot in the future | registration and payment deleted, capacity + 1 |
| 4 | attempt | active, paid, both certificates valid | 1 attempt, status `finished` |
| 5 | registration | error inside the transaction (duplicate key), then ROLLBACK | capacity back to 1, no registration |
| 6 | registration | two candidates, last place (see Concurrency) | one registration, capacity 0 |

### Rollback after an error

If the `INSERT` into `registrations` fails after the capacity was already decreased (for example the key
`reg_id` is already used, error `duplicate key value violates unique constraint "registrations_pkey"`),
the transaction is aborted. After `ROLLBACK` the capacity of the slot is back to its old value and no
registration exists, so there is no partial result: a place is never taken without a registration.
This is Case 5 in `tests.sql`.

### Concurrency

**1. Two candidates take the last place** (`registration.sql`, Case 6)

| | |
|---|---|
| Threatened rule | A slot must not have more registrations than its capacity (no overbooking) |
| Participants | A and B book the same slot, one place left |
| Protection | Read Committed + row lock `SELECT ... FOR UPDATE` on the `time_slot` row, as a separate first statement |
| Behaviour | B waits until A finishes, then sees capacity 0 |

| Phase | A | B |
|---|---|---|
| 1 | `BEGIN`, `SELECT ... FOR UPDATE` (lock acquired), CTE: capacity 1 -> 0, registration inserted | `BEGIN`, `SELECT ... FOR UPDATE` **waits** (`wait_event_type = Lock`) |
| 2 | `COMMIT` (lock released) | the `SELECT` continues |
| 3 | done | CTE: `capacity > 0` is false, 0 rows changed; `COMMIT` |

Exactly one candidate gets the place. Without the lock both transactions would read capacity 1 and both would
register (overbooking). The lock is a separate statement, so the CTE that follows gets a new snapshot and
already sees A's committed change. While B waits, `observe.sql` shows B with `wait_event_type = Lock`
and A as `idle in transaction`.

**2. Cancellation and recording the attempt at the same time** (`cancel.sql`, `attempt.sql`)

| | |
|---|---|
| Threatened rule | A registration must not be both deleted and finished |
| Protection | both transactions start with `SELECT ... FROM registrations WHERE reg_id = ... FOR UPDATE` |
| Behaviour | the second transaction waits, then checks the new state |

| If the first one is | The second one then |
|---|---|
| `attempt` (status becomes `finished`) | `cancel` finds no active registration and changes nothing |
| `cancel` (registration deleted) | `attempt` finds no registration and changes nothing |

The two transactions take locks in the same order (registration first), so they cannot block each other in a deadlock.
## Workload and performance

Describe data size and distribution, important operations, and workload priorities.
Include plans for two queries and at least one before/after index experiment, preserving comparable inputs.
Explain observations, limitations, correctness checks, and your final index choices.

## Contribution record

Add one row per student. Describe each person's role in shared work.

| Student | Technical responsibility | Submitted artifact or section | Decision and verification |
| ------- | ------------------------ | ----------------------------- | ------------------------- |

## AI disclosure

State whether AI was used. If it was, identify the tool, date, original prompts, affected work,
and how you checked and revised its output.
