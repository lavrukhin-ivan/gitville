create or replace package body city_sim_pkg as

  c_job_name    constant varchar2(30) := 'CITY_TICK_JOB';
  c_min_people  constant pls_integer  := 10;    -- below this, someone always moves in
  c_move_in_pct constant number       := 0.05;  -- otherwise, chance a tick is a move-in

  type t_names is table of varchar2(50);
  g_first_names t_names := t_names(
    'Anna', 'Boris', 'Clara', 'David', 'Elena', 'Felix', 'Greta', 'Hugo', 'Irina', 'Jonas',
    'Katya', 'Leo', 'Maria', 'Nikolai', 'Olga', 'Pavel', 'Quinn', 'Rosa', 'Sergei', 'Tanya',
    'Ulrich', 'Vera', 'Walter', 'Xenia', 'Yuri', 'Zoe');
  g_last_names t_names := t_names(
    'Ivanova', 'Smith', 'Petrov', 'Garcia', 'Novak', 'Kowalski', 'Muller', 'Rossi', 'Berg', 'Larsen',
    'Sokolov', 'Brown', 'Dubois', 'Horvat', 'Jensen', 'Kuznetsova', 'Lindqvist', 'Moreau', 'Orlov', 'Weber');
  g_districts t_names := t_names(
    'Old Town', 'Harbor', 'Riverside', 'Tech Park', 'Green Hills', 'Market Square');

  function pick(p_list in t_names) return varchar2 is
  begin
    return p_list(trunc(dbms_random.value(1, p_list.count + 1)));
  end pick;

  function money(p_min in number, p_max in number) return number is
  begin
    return round(dbms_random.value(p_min, p_max), 2);
  end money;

  procedure log_event(p_person_id   in number,
                      p_system_code in varchar2,
                      p_event_type  in varchar2,
                      p_status      in varchar2,
                      p_details     in varchar2,
                      p_payload     in varchar2 default null) is
  begin
    insert into city_event (person_id, system_code, event_type, status, details, payload)
    values (p_person_id, p_system_code, p_event_type, p_status, substr(p_details, 1, 4000), json(p_payload));
  end log_event;

  function random_person(p_exclude in number default null) return number is
    l_person_id person.person_id%type;
  begin
    select person_id into l_person_id
      from person
     where status = 'ACTIVE'
       and (p_exclude is null or person_id != p_exclude)
     order by dbms_random.value
     fetch first 1 row only;
    return l_person_id;
  exception
    when no_data_found then
      return null;
  end random_person;

  function person_name(p_person_id in number) return varchar2 is
    l_name varchar2(101);
  begin
    select first_name || ' ' || last_name into l_name from person where person_id = p_person_id;
    return l_name;
  end person_name;

  function random_system return varchar2 is
    l_code it_system.system_code%type;
  begin
    -- Weighted pick: walk the running total until it passes a random point.
    select system_code into l_code
      from (select system_code,
                   sum(weight) over (order by system_code) as upto,
                   sum(weight) over ()                     as total
              from it_system
             where is_active and weight > 0)
     where upto > dbms_random.value * total
     order by upto
     fetch first 1 row only;
    return l_code;
  end random_system;

  function move_in return number is
    l_person_id person.person_id%type;
    l_first     person.first_name%type := pick(g_first_names);
    l_last      person.last_name%type  := pick(g_last_names);
    l_district  person.district%type   := pick(g_districts);
  begin
    insert into person (first_name, last_name, birth_date, district)
    values (l_first, l_last, trunc(sysdate - dbms_random.value(18 * 365, 80 * 365)), l_district)
    returning person_id into l_person_id;

    log_event(l_person_id, 'CITY', 'MOVED_IN', 'OK',
              l_first || ' ' || l_last || ' moved into ' || l_district);
    return l_person_id;
  end move_in;

  ---------------------------------------------------------------------------
  -- Bank scenarios
  ---------------------------------------------------------------------------
  procedure bank_event(p_person_id in number) is
    l_customer_id number;
    l_current     number;
    l_savings     number;
    l_other       number;
    l_other_acc   number;
    l_amount      number;
    l_txn_id      number;
    l_type        varchar2(40);
    l_details     varchar2(4000);
    l_roll        number := dbms_random.value;
  begin
    l_customer_id := gv_bank.bank_account_pkg.find_customer(p_person_id);
    l_current     := gv_bank.bank_account_pkg.find_account(p_person_id, 'CURRENT');

    if l_customer_id is null or l_current is null then
      l_type        := 'OPEN_ACCOUNT';
      l_customer_id := gv_bank.bank_account_pkg.open_customer(p_person_id);
      l_current     := gv_bank.bank_account_pkg.open_account(l_customer_id, 'CURRENT');
      l_amount      := money(50, 500);
      l_txn_id      := gv_bank.bank_txn_pkg.deposit(l_current, l_amount, 'Opening deposit');
      l_details     := 'Opened a current account with ' || l_amount || ' GVD';

    elsif l_roll < 0.25 then
      l_type    := 'SALARY';
      l_amount  := money(1000, 3000);
      l_txn_id  := gv_bank.bank_txn_pkg.deposit(l_current, l_amount, 'Salary');
      l_details := 'Received salary of ' || l_amount || ' GVD';

    elsif l_roll < 0.50 then
      l_type    := 'CASH_WITHDRAWAL';
      l_amount  := money(20, 400);
      l_txn_id  := gv_bank.bank_txn_pkg.withdraw(l_current, l_amount);
      l_details := 'Withdrew ' || l_amount || ' GVD from an ATM';

    elsif l_roll < 0.80 then
      l_type      := 'TRANSFER';
      l_other     := random_person(p_exclude => p_person_id);
      l_other_acc := case when l_other is not null
                          then gv_bank.bank_account_pkg.find_account(l_other, 'CURRENT') end;
      if l_other_acc is null then
        l_type    := 'BALANCE_CHECK';
        l_details := 'Wanted to send money but found nobody with an account; balance is '
                     || gv_bank.bank_account_pkg.balance(l_current) || ' GVD';
      else
        l_amount  := money(10, 250);
        l_txn_id  := gv_bank.bank_txn_pkg.transfer(l_current, l_other_acc, l_amount, 'Payment to a neighbour');
        l_details := 'Sent ' || l_amount || ' GVD to ' || person_name(l_other);
      end if;

    elsif l_roll < 0.92 then
      l_savings := gv_bank.bank_account_pkg.find_account(p_person_id, 'SAVINGS');
      if l_savings is null then
        l_type    := 'OPEN_SAVINGS';
        l_savings := gv_bank.bank_account_pkg.open_account(l_customer_id, 'SAVINGS');
        l_details := 'Opened a savings account';
      else
        l_type    := 'SAVE_MONEY';
        l_amount  := money(50, 500);
        l_txn_id  := gv_bank.bank_txn_pkg.transfer(l_current, l_savings, l_amount, 'Move to savings');
        l_details := 'Moved ' || l_amount || ' GVD to savings';
      end if;

    else
      l_type    := 'BALANCE_CHECK';
      l_details := 'Checked balance: ' || gv_bank.bank_account_pkg.balance(l_current) || ' GVD';
    end if;

    log_event(p_person_id, 'BANK', l_type, 'OK', l_details,
              json_object('account_id' value l_current,
                                         'amount'     value l_amount,
                                         'txn_id'     value l_txn_id absent on null));
  exception
    when others then
      -- The bank refused (e.g. not enough money). Undo partial work, keep a record of the attempt.
      rollback to before_event;
      log_event(p_person_id, 'BANK', nvl(l_type, 'UNKNOWN'), 'FAILED',
                nvl(l_details, l_type) || ': ' || sqlerrm,
                json_object('account_id' value l_current,
                                           'amount'     value l_amount absent on null));
  end bank_event;

  ---------------------------------------------------------------------------
  procedure tick(p_events in pls_integer default 1) is
    l_people    pls_integer;
    l_person_id number;
    l_dummy     number;
  begin
    for i in 1 .. nvl(p_events, 1) loop
      savepoint before_event;

      select count(*) into l_people from person where status = 'ACTIVE';
      if l_people < c_min_people or dbms_random.value < c_move_in_pct then
        l_dummy := move_in;
      else
        l_person_id := random_person;
        case random_system
          when 'BANK' then bank_event(l_person_id);
        end case;
      end if;

      commit;
    end loop;
  end tick;

  procedure start_job(p_interval_minutes in pls_integer default 5,
                      p_events           in pls_integer default 1) is
  begin
    stop_job;
    dbms_scheduler.create_job(
      job_name        => c_job_name,
      job_type        => 'PLSQL_BLOCK',
      job_action      => 'begin city_sim_pkg.tick(' || to_char(nvl(p_events, 1)) || '); end;',
      start_date      => systimestamp,
      repeat_interval => 'FREQ=MINUTELY;INTERVAL=' || to_char(p_interval_minutes),
      enabled         => true,
      comments        => 'Gitville: generates city life events');
  end start_job;

  procedure stop_job is
  begin
    dbms_scheduler.drop_job(c_job_name, force => true);
  exception
    when others then
      if sqlcode != -27475 then raise; end if; -- job does not exist
  end stop_job;

end city_sim_pkg;
/
