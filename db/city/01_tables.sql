-- GV_CITY: the city core. Citizens, the IT systems they use, and the event log.

create table if not exists person (
  person_id    number generated always as identity primary key,
  first_name   varchar2(50)  not null,
  last_name    varchar2(50)  not null,
  birth_date   date          not null,
  district     varchar2(30)  not null,
  status       varchar2(10)  default 'ACTIVE' not null
               constraint person_status_chk check (status in ('ACTIVE', 'MOVED_OUT')),
  moved_in_at  timestamp     default systimestamp not null
);

create table if not exists it_system (
  system_code  varchar2(20)  primary key,
  name         varchar2(100) not null,
  is_active    boolean       default true not null,
  weight       number        default 1 not null   -- relative chance the simulator picks it (0 = never)
);

create table if not exists city_event (
  event_id     number generated always as identity primary key,
  occurred_at  timestamp     default systimestamp not null,
  person_id    number        not null constraint city_event_person_fk references person,
  system_code  varchar2(20)  not null constraint city_event_system_fk references it_system,
  event_type   varchar2(40)  not null,
  status       varchar2(10)  not null constraint city_event_status_chk check (status in ('OK', 'FAILED')),
  details      varchar2(4000),
  payload      json
);

-- What can happen in each system. The simulator picks a system by it_system.weight,
-- then an event type of that system by event_type.weight, rolls an amount between
-- min_amount and max_amount (if set) and calls the action procedure.
create table if not exists event_type (
  system_code  varchar2(20)  not null constraint event_type_system_fk references it_system,
  event_type   varchar2(40)  not null,
  description  varchar2(200),
  weight       number        default 1 not null    -- relative chance within the system
               constraint event_type_weight_chk check (weight >= 0),
  min_amount   number(18,2),
  max_amount   number(18,2),
  action       varchar2(128) not null,              -- package.procedure, see city_util_pkg for the contract
  is_active    boolean       default true not null,
  constraint event_type_pk primary key (system_code, event_type),
  constraint event_type_amount_chk check (
    (min_amount is null and max_amount is null) or
    (min_amount is not null and max_amount is not null and 0 <= min_amount and min_amount <= max_amount))
);

create index if not exists city_event_person_ix on city_event (person_id);
create index if not exists city_event_time_ix   on city_event (occurred_at);

merge into it_system t
using (select 'CITY' code, 'City registry'     name, 0 weight from dual union all
       select 'BANK' code, 'Bank of Gitville'  name, 1 weight from dual) s
   on (t.system_code = s.code)
 when not matched then insert (system_code, name, weight) values (s.code, s.name, s.weight);

-- v1 had CITY at weight 0 (move-ins were hardcoded). Now it is a normal system.
update it_system set weight = 0.1 where system_code = 'CITY' and weight = 0;

-- Seed event types. Only missing rows are inserted, so your own edits survive a reinstall.
merge into event_type t
using (
  select 'CITY' sys, 'MOVED_IN' typ, 'A new citizen moves into Gitville' descr, 1 w, null mn, null mx, 'city_actions_pkg.move_in' act from dual union all
  select 'CITY', 'RELOCATED',        'A citizen moves to another district',         1, null, null, 'city_actions_pkg.relocate'          from dual union all
  select 'BANK', 'OPEN_ACCOUNT',     'Becomes a customer, opens a current account', 3,   50,  500, 'bank_actions_pkg.open_account'     from dual union all
  select 'BANK', 'SALARY',           'Salary arrives on the current account',      25, 1000, 3000, 'bank_actions_pkg.salary'           from dual union all
  select 'BANK', 'CASH_WITHDRAWAL',  'Takes cash from an ATM',                     25,   20,  400, 'bank_actions_pkg.cash_withdrawal'  from dual union all
  select 'BANK', 'TRANSFER',         'Pays another citizen',                       30,   10,  250, 'bank_actions_pkg.transfer'         from dual union all
  select 'BANK', 'OPEN_SAVINGS',     'Opens a savings account',                     4, null, null, 'bank_actions_pkg.open_savings'     from dual union all
  select 'BANK', 'SAVE_MONEY',       'Moves money from current to savings',         8,   50,  500, 'bank_actions_pkg.save_money'       from dual union all
  select 'BANK', 'SAVINGS_INTEREST', 'Bank pays interest on savings',               3,    1,   30, 'bank_actions_pkg.savings_interest' from dual union all
  select 'BANK', 'ACCOUNT_FEE',      'Bank charges a service fee',                  3,    1,    5, 'bank_actions_pkg.account_fee'      from dual union all
  select 'BANK', 'BALANCE_CHECK',    'Looks at the balance',                        8, null, null, 'bank_actions_pkg.balance_check'    from dual
) s
   on (t.system_code = s.sys and t.event_type = s.typ)
 when not matched then
   insert (system_code, event_type, description, weight, min_amount, max_amount, action)
   values (s.sys, s.typ, s.descr, s.w, s.mn, s.mx, s.act);
commit;

-- Every logged event must be a known type.
declare
  e_exists exception; pragma exception_init(e_exists, -2275);
begin
  execute immediate 'alter table city_event add constraint city_event_type_fk
                     foreign key (system_code, event_type) references event_type';
exception
  when e_exists then null;
end;
/

-- The bank links its customers to citizens.
grant select, references on person to gv_bank;
