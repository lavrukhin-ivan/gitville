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

create index if not exists city_event_person_ix on city_event (person_id);
create index if not exists city_event_time_ix   on city_event (occurred_at);

merge into it_system t
using (select 'CITY' code, 'City registry'     name, 0 weight from dual union all
       select 'BANK' code, 'Bank of Gitville'  name, 1 weight from dual) s
   on (t.system_code = s.code)
 when not matched then insert (system_code, name, weight) values (s.code, s.name, s.weight);
commit;

-- The bank links its customers to citizens.
grant select, references on person to gv_bank;
