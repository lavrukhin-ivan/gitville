-- Human-readable lists.

create or replace view v_accounts as
select a.account_id,
       a.account_no,
       nvl(p.first_name || ' ' || p.last_name, 'Bank of Gitville') as owner,
       a.account_type,
       a.currency,
       a.balance,
       a.status,
       a.opened_at
  from account a
  left join customer c       on c.customer_id = a.customer_id
  left join gv_city.person p on p.person_id   = c.person_id;

create or replace view v_statement as
select l.account_id,
       a.account_no,
       t.created_at,
       t.txn_id,
       t.txn_type,
       t.description,
       l.amount,
       l.balance_after
  from ledger_entry l
  join bank_txn t on t.txn_id    = l.txn_id
  join account a  on a.account_id = l.account_id;

-- Should always return no rows: every transaction balances, every balance matches its ledger.
create or replace view v_ledger_check as
select 'UNBALANCED_TXN' as problem, txn_id as id, sum(amount) as diff
  from ledger_entry
 group by txn_id
having sum(amount) != 0
union all
select 'BALANCE_MISMATCH', a.account_id, a.balance - nvl(sum(l.amount), 0)
  from account a
  left join ledger_entry l on l.account_id = a.account_id
 group by a.account_id, a.balance
having a.balance != nvl(sum(l.amount), 0);
