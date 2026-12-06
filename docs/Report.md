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

Three transactions cover the life of a registration: booking a slot, recording the exam attempt and cancelling.
Each one changes several rows that must change together, so each runs as one `BEGIN ... COMMIT` and first
locks the key row with a separate `SELECT ... FOR UPDATE`. The business checks are written as CTEs. If a check
fails, the data-modifying statement changes 0 rows, so nothing is saved even though the transaction ends with `COMMIT`.

| File | Transaction | Row locked first | Changes that must succeed together |
|---|---|---|---|
| `sql/transactions/registration.sql` | Candidate books a slot | the `time_slot` row | `time_slot.capacity - 1` and a new `registrations` row with status `active` |
| `sql/transactions/attempt.sql` | Registration becomes an exam attempt | the `registrations` row | a new `attempt` row and `registrations.status = 'finished'` |
| `sql/transactions/cancel.sql` | Candidate cancels a registration | the `registrations` row, then the `time_slot` row | `registrations.status = 'cancelled'`, `payment.amount` becomes negative (refund), `time_slot.capacity + 1` |

The input values are written in the files: slot 18415 (practice, category B, center 20, 2026-12-26 10:00 Kyiv time),
candidate 1, registration 57236 and attempt 48554.

### Rules checked inside the transactions

| Transaction | Rule | How it is checked | Fails when |
|---|---|---|---|
| registration | The slot has a free place | `capacity > 0` in CTE `new_slot` | capacity is 0 |
| registration | Candidate is old enough for the category | CTE `valid_age`: `c.age >= k.min_age` (tables `candidates`, `category`) | the candidate is younger than the category minimum |
| registration | Up to four registrations per calendar month, cancelled ones included | CTE `month_count`, condition `n_reg < 4` | the candidate already has 4 registrations this month |
| registration | At least 10 days between exams | CTE `too_close`, condition `NOT EXISTS (SELECT 1 FROM too_close)` | an active or finished registration of the candidate is within 10 days of the new slot |
| attempt | Registration is active | `status = 'active'` in CTE `reg` | the registration is cancelled, finished or ignored |
| attempt | Valid medical certificate on the exam date | CTE `medical` | the certificate is missing or expired |
| attempt | Training certificate for the category; for a practical exam it must be a `practice` certificate valid on the exam date | CTE `training` | the certificate is missing, or expired for a practical exam |
| attempt | The registration is paid | CTE `paid` | there is no payment row |
| cancel | Only an active registration, at least 2 hours before the slot starts | `status = 'active'` and `starts_at > now() + interval '2 hour'` in CTE `target` | the registration is finished or cancelled, or the slot starts in less than 2 hours |

Sources and assumptions: the 10-day interval follows the МВС guidance on e-booking
(https://hsc.gov.ua/2026/06/23/zapis-na-ispiti-v-servisnih-tsentrah-mvs-shho-varto-znati-pro-obmezhennya-v-sistemi-e-zapisu/).
The monthly limit is our simplification based on the same page, which names four registrations per month.
Registrations are counted by `registered_at` in the month of `current_date`. `registration.sql` writes a fixed
`registered_at` (2026-12-02), so the files are meant to be run in December 2026.

### Tests

`sql/transactions/tests.sql` has six cases. Each case states the situation and the steps, resets the rows it uses
(registrations 57236, 57237 and 900001–900005, their payments and attempts, capacity of slot 18415 back to 1),
runs the transaction code exactly as it is in the transaction file and ends with a `SELECT` of the resulting state.
The expected result is written as a comment after the case. Cases 2 and 3 continue from Case 1.
Case 6 runs in two query tools (A and B) in the order shown in the file; `observe.sql` shows the waiting session.
The screenshots of the final `SELECT` of each case are in `sql/transactions/evidence/`.

| Case | Transaction | Situation | Expected | Observed |
|---|---|---|---|---|
| 1 | registration | candidate 1 books slot 18415, one place left | `INSERT 0 1`, registration 57236 `active`, capacity 1 -> 0 | capacity 0, 57236 `active` |
| 2 | attempt | registration 57236 is paid (200), both certificates are valid on 2026-12-26 | attempt 48554 `passed`, registration `finished` | 57236 `finished`, attempt 48554 `passed` |
| 3 | cancel | active paid registration, the slot starts on 2026-12-26 | registration `cancelled`, payment 200 -> -200, capacity 0 -> 1 | `cancelled`, amount -200, capacity 1 |
| 4 | registration | the candidate already has four cancelled registrations in December | `INSERT 0 0`, no registration, capacity stays 1 | no registration 57236, capacity 1 |
| 5 | registration | the candidate has an active registration on 2026-12-18, 8 days before the slot | `INSERT 0 0`, no registration, capacity stays 1 | no registration 57236, capacity 1 |
| 6 | registration | A (candidate 1) and B (candidate 2) book the last place at the same time | only A is registered, capacity 0 | one registration (57236, candidate 1), capacity 0 |

Cases 1–3 are the normal process with every check passing. Cases 4 and 5 check the business rules that are
not database constraints: the registration is refused and the capacity does not change. Case 6 checks concurrency.

#### Evidence

Case 1: registration created, the last place is taken.

![Case 1](../sql/transactions/evidence/Case%201.png)

Case 2: the paid registration becomes a passed attempt.

![Case 2](../sql/transactions/evidence/Case%202.png)

Case 3: the registration is cancelled, the payment is refunded and the place is free again.

![Case 3](../sql/transactions/evidence/Case%203.png)

Case 4: the fifth registration in a month is refused.

![Case 4](../sql/transactions/evidence/Case%204.png)

Case 5: a registration less than 10 days after another exam is refused.

![Case 5](../sql/transactions/evidence/Case%205.png)

Case 6: two candidates, one place: only A is registered.

![Case 6](../sql/transactions/evidence/Case%206.png)

### Rollback after an error

If the statement that inserts the registration fails, for example because `reg_id` 57236 is already used
(`duplicate key value violates unique constraint "registrations_pkey"`), the whole statement fails, including the
capacity update in its CTE. The transaction is aborted and `COMMIT` ends it as `ROLLBACK`. The capacity keeps its
old value and no registration is added, so a place is never taken without a registration. We checked this by running
`registration.sql` a second time while registration 57236 existed; this case is not part of `tests.sql`.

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
| 1 | `BEGIN`, `SELECT ... FOR UPDATE` (lock acquired) | |
| 2 | | `BEGIN`, `SELECT ... FOR UPDATE` **waits** (`wait_event_type = Lock`) |
| 3 | CTE: capacity 1 -> 0, registration 57236 inserted; `COMMIT` (lock released) | the `SELECT` continues |
| 4 | done | CTE: `capacity > 0` is false, `INSERT 0 0`; `COMMIT` |

Exactly one candidate gets the place. Without the lock both transactions would read capacity 1 and both would
register (overbooking). The lock is a separate statement, so the CTE that follows gets a new snapshot and
already sees A's committed change. While B waits, `observe.sql` shows `baza_B` with `wait_event_type = Lock`.

**2. Cancellation and recording the attempt at the same time** (`cancel.sql`, `attempt.sql`)

| | |
|---|---|
| Threatened rule | A registration must not be both cancelled and finished |
| Protection | both transactions start with `SELECT ... FROM registrations WHERE reg_id = ... FOR UPDATE` |
| Behaviour | the second transaction waits, then checks the new state |

| If the first one is | The second one then |
|---|---|
| `attempt` (status becomes `finished`) | `cancel` finds no active registration and changes nothing |
| `cancel` (status becomes `cancelled`) | `attempt` finds no active registration and changes nothing |

The two transactions lock the registration first, so they take locks in the same order and cannot deadlock.
This case is not part of `tests.sql`; running `cancel.sql` on a finished registration and `attempt.sql` on a
cancelled one gives `UPDATE 0` and leaves the data unchanged.

### Known limitations

- `attempt.sql` does not check that the exam has already taken place: in Case 2 the result for 2026-12-26 is recorded earlier.
- `registration.sql` does not check that the theory exam is passed before a practical one, or that the candidate has not
  passed this category already (candidate 1 passed practice B in September 2026 and can register again).
- The input values (slot, candidate, registration and attempt IDs) are written in the files and must be changed by hand
  for another run.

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
