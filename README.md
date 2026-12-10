# Gitville

A fictional city that lives on its own. Every few minutes a citizen interacts with one of the
city's IT systems (a bank today; shops, taxi and more later), and the outcome is recorded as an event.

## Layout

| Schema    | Owns                                                               | Folder     |
|-----------|--------------------------------------------------------------------|------------|
| `GV_CITY` | citizens (`person`), IT systems, event types, `city_event` log, simulator | `db/city`  |
| `GV_BANK` | Bank of Gitville: customers, accounts, double-entry ledger         | `db/bank`  |

Each IT system gets its own schema and exposes PL/SQL packages to the rest of the city.
Other systems never touch its tables directly.

### Bank
- `bank_account_pkg`: open customer/account, find accounts, freeze, unfreeze, close.
- `bank_txn_pkg`: deposit, withdraw, transfer, charge_fee, pay_interest.
  Every call posts one `bank_txn` with two ledger entries that sum to zero, locks accounts in
  a fixed order (no deadlocks), and either fully succeeds or raises a `bank_err` exception.
  The API never commits; the caller owns the transaction.
- Views: `v_accounts`, `v_statement`, `v_ledger_check` (must always be empty).

### City simulator
`city_sim_pkg.tick(n)` generates `n` events. A scheduler job `CITY_TICK_JOB` calls it
every `SIM_INTERVAL_MINUTES`. Each event:

1. picks a random citizen,
2. picks a system by `it_system.weight`,
3. picks an event type of that system by `event_type.weight`,
4. rolls an amount between `min_amount` and `max_amount` (if set),
5. calls the type's `action` procedure and logs the result in `city_event`.

Everything about what happens is data in `event_type`: change weights or amounts, switch types
off with `is_active`, or add a new one. Actions live in `city_actions_pkg` and `bank_actions_pkg`;
the contract they follow is documented in `city_util_pkg`. If an action does not fit the citizen
(no account yet, already has savings...) it raises `not_applicable` and the simulator rolls another
type. If the system refuses (not enough money) the event is logged as `FAILED` with the reason.

`v_event_types` shows each type's effective chance and whether its action procedure exists.
Reinstalling only adds missing seed rows, so your edits to `event_type` are kept.

## Setup

Requires Docker with an Oracle Free container (e.g. `gvenzl/oracle-free`).

```bash
cp .env.example .env    # set container name and passwords
./db/install.sh         # safe to re-run; upgrades in place
./db/install.sh --reset # wipe everything and start over
```

## Looking around

Connect as `GV_CITY` or `GV_BANK` to `localhost:1521/FREEPDB1` (SQL Developer, DBeaver, sqlplus).

```sql
-- GV_CITY
select * from v_event_feed order by event_id desc fetch first 20 rows only;
select * from v_citizens;
select * from v_event_types;      -- what can happen, and how likely
exec city_sim_pkg.tick(10)        -- make something happen now
var e number
exec :e := city_sim_pkg.run_event('BANK', 'SALARY')   -- run one specific type
update event_type set weight = 50 where event_type = 'SALARY';  -- payday!
exec city_sim_pkg.start_job(1)    -- change the pace: every minute
exec city_sim_pkg.stop_job

-- GV_BANK
select * from v_accounts order by balance desc;
select * from v_statement where account_no = 'GV0001000001' order by txn_id;
select * from v_ledger_check;     -- no rows = books are balanced
```
