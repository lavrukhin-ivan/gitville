-- GV_BANK: Bank of Gitville.
-- Money moves only through the double-entry ledger: every transaction has entries
-- on two accounts that sum to zero. Cash deposits and withdrawals go against the
-- bank's own INTERNAL accounts (cash vault, fees, interest).

create table if not exists customer (
  customer_id     number generated always as identity primary key,
  person_id       number       not null
                  constraint customer_person_uk unique
                  constraint customer_person_fk references gv_city.person,
  status          varchar2(10) default 'ACTIVE' not null
                  constraint customer_status_chk check (status in ('ACTIVE', 'BLOCKED')),
  customer_since  timestamp    default systimestamp not null
);

create sequence if not exists account_no_seq start with 1000001 nocache;

create table if not exists account (
  account_id    number generated always as identity primary key,
  account_no    varchar2(20)  not null constraint account_no_uk unique,
  customer_id   number        constraint account_customer_fk references customer,
  account_type  varchar2(10)  not null
                constraint account_type_chk check (account_type in ('CURRENT', 'SAVINGS', 'INTERNAL')),
  currency      char(3)       default 'GVD' not null,   -- Gitville dollar
  balance       number(18,2)  default 0 not null,
  status        varchar2(10)  default 'OPEN' not null
                constraint account_status_chk check (status in ('OPEN', 'FROZEN', 'CLOSED')),
  opened_at     timestamp     default systimestamp not null,
  closed_at     timestamp,
  constraint account_owner_chk   check ((account_type = 'INTERNAL' and customer_id is null)
                                      or (account_type <> 'INTERNAL' and customer_id is not null)),
  constraint account_balance_chk check (account_type = 'INTERNAL' or balance >= 0)
);

create index if not exists account_customer_ix on account (customer_id);

create table if not exists bank_txn (
  txn_id       number generated always as identity primary key,
  txn_type     varchar2(12)  not null
               constraint bank_txn_type_chk check (txn_type in ('DEPOSIT', 'WITHDRAWAL', 'TRANSFER', 'FEE', 'INTEREST')),
  amount       number(18,2)  not null constraint bank_txn_amount_chk check (amount > 0),
  currency     char(3)       not null,
  description  varchar2(400),
  created_at   timestamp     default systimestamp not null
);

create table if not exists ledger_entry (
  entry_id       number generated always as identity primary key,
  txn_id         number        not null constraint ledger_txn_fk references bank_txn,
  account_id     number        not null constraint ledger_account_fk references account,
  amount         number(18,2)  not null,   -- signed: + money in, - money out
  balance_after  number(18,2)  not null
);

create index if not exists ledger_account_ix on ledger_entry (account_id);
create index if not exists ledger_txn_ix     on ledger_entry (txn_id);

-- The bank's own accounts.
merge into account t
using (select 'GV-CASH'     account_no from dual union all
       select 'GV-FEES'     account_no from dual union all
       select 'GV-INTEREST' account_no from dual) s
   on (t.account_no = s.account_no)
 when not matched then insert (account_no, account_type) values (s.account_no, 'INTERNAL');
commit;
