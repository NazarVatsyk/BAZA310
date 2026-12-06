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


Booking is one transaction (`sql/transactions/book.sql`). Two changes must succeed together:

| # | Change | Table |
|---|---|---|
| 1 | Candidate gets a place in the slot | `exams.registrations` |
| 2 | Candidate pays for the place | `exams.payment` |

If the registration is not created, the payment must not exist either. One statement guarantees this:
a data-modifying CTE `accepted` inserts the registration and `RETURNING` passes its `reg_id` to the payment
insert. The registration is created only if the slot is in the future, has a free place, and the candidate
is not already registered for it. Otherwise the CTE returns 0 rows and no payment is inserted.

Tests are in `sql/transactions/tests.sql` (Setup SQL, Expected result, Operation, Assertion SQL with
`actual / expected / pass`).

| Case | Situation | State after | Outcome |
|---|---|---|---|
| 1 | Normal booking, candidate 900001 | 1 registration, 1 payment | COMMIT |
| 2 | Same candidate books the same slot again | still 1 registration, 1 payment | 0 rows, nothing inserted |
| 3 | Slot is full, candidate 900002 books | 0 registrations for 900002 | 0 rows, no payment |
| 5 | Booking, then ROLLBACK | before ROLLBACK 1 and 1, after 0 and 0 | no partial result |
| 6 | Error inside the transaction (capacity = -1 violates CHECK `capacity_nonnegative`, SQLSTATE 23514) | nothing saved, retry succeeds | no partial result |

### Concurrency: two candidates take the last place

| | |
|---|---|
| Threatened rule | A slot must not have more registrations than its capacity (no overbooking) |
| Participants | A: candidate 900001, B: candidate 900002, same slot 900001 |
| Protection | Read Committed + row lock `SELECT ... FOR UPDATE` on the `exams.time_slot` row |
| Behaviour | B waits until A finishes, then sees A's registration |

| Phase | A (candidate 900001) | B (candidate 900002) |
|---|---|---|
| 1 | `BEGIN`, `SELECT ... FOR UPDATE` (lock acquired), CTE registers 900001 and adds payment | `BEGIN`, `SELECT ... FOR UPDATE` **waits** (`wait_event_type = Lock`) |
| 2 | `COMMIT` (lock released) | the `SELECT` continues, B now sees A's registration |
| 3 | done | CTE: no free place, returns 0 rows, no payment; `COMMIT` |

Result: exactly one candidate is registered and paid (900001), candidate 900002 is rejected.
Without the lock both transactions would count the free places at the same time, both would see one
free place and both would register (overbooking). While B waits, `observe.sql` shows B with
`wait_event_type = Lock` and A as `idle in transaction`.

Assertion for case 4 (`tests.sql`): 900001 has 1 registration, 900002 has 0, the slot has 1 payment.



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
