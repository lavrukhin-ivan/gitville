create or replace package body city_sim_pkg as

  c_job_name     constant varchar2(30) := 'CITY_TICK_JOB';
  c_min_people   constant pls_integer  := 10;  -- below this, someone always moves in
  c_max_attempts constant pls_integer  := 10;  -- event types to try before giving up on a citizen

  subtype t_event_type is event_type%rowtype;

  procedure log_event(p_person_id   in number,
                      p_system_code in varchar2,
                      p_event_type  in varchar2,
                      p_status      in varchar2,
                      p_details     in varchar2,
                      p_payload     in varchar2,
                      p_event_id    out number) is
  begin
    insert into city_event (person_id, system_code, event_type, status, details, payload)
    values (p_person_id, p_system_code, p_event_type, p_status, substr(p_details, 1, 4000), json(p_payload))
    returning event_id into p_event_id;
  end log_event;

  -- Weighted random picks. p_skip lists event types to leave out, as ',A,B,'.
  function random_system return varchar2 is
    l_code it_system.system_code%type;
    l_roll number := dbms_random.value;
  begin
    select system_code into l_code
      from (select system_code,
                   sum(weight) over (order by system_code) as upto,
                   sum(weight) over ()                     as total
              from it_system
             where is_active and weight > 0)
     where upto > l_roll * total
     order by upto
     fetch first 1 row only;
    return l_code;
  exception
    when no_data_found then
      return null;
  end random_system;

  function random_event_type(p_system_code in varchar2, p_skip in varchar2) return t_event_type is
    l_type t_event_type;
    l_roll number := dbms_random.value;
  begin
    select system_code, event_type, description, weight, min_amount, max_amount, action, is_active
      into l_type
      from (select t.*,
                   sum(weight) over (order by event_type) as upto,
                   sum(weight) over ()                    as total
              from event_type t
             where system_code = p_system_code
               and is_active and weight > 0
               and instr(p_skip, ',' || event_type || ',') = 0)
     where upto > l_roll * total
     order by upto
     fetch first 1 row only;
    return l_type;
  exception
    when no_data_found then
      return null;
  end random_event_type;

  function roll_amount(p_type in t_event_type) return number is
  begin
    if p_type.min_amount is null then
      return null;
    end if;
    return round(dbms_random.value(p_type.min_amount, p_type.max_amount), 2);
  end roll_amount;

  -- Runs one event type for one citizen. Returns event_id, or null if it did not apply.
  -- Errors from the action are logged as FAILED events; nothing is committed here.
  function execute_event(p_type in t_event_type, p_person_id in number) return number is
    l_person_id number := p_person_id;
    l_amount    number := roll_amount(p_type);
    l_details   varchar2(4000);
    l_payload   varchar2(4000);
    l_event_id  number;
  begin
    savepoint before_event;
    begin
      execute immediate 'begin ' || dbms_assert.qualified_sql_name(p_type.action) || '(:p, :a, :d, :j); end;'
        using in out l_person_id, in l_amount, out l_details, out l_payload;
    exception
      when city_util_pkg.not_applicable then
        rollback to before_event;
        return null;
      when others then
        l_details := p_type.description || ': ' || sqlerrm;
        rollback to before_event;
        log_event(p_person_id, p_type.system_code, p_type.event_type, 'FAILED', l_details,
                  json_object('amount' value l_amount absent on null), l_event_id);
        return l_event_id;
    end;
    log_event(l_person_id, p_type.system_code, p_type.event_type, 'OK', l_details, l_payload, l_event_id);
    return l_event_id;
  end execute_event;

  function load_type(p_system_code in varchar2, p_event_type in varchar2) return t_event_type is
    l_type t_event_type;
  begin
    select * into l_type from event_type where system_code = p_system_code and event_type = p_event_type;
    return l_type;
  exception
    when no_data_found then
      raise_application_error(-20101, 'Unknown event type ' || p_system_code || '.' || p_event_type);
  end load_type;

  ---------------------------------------------------------------------------
  procedure one_event is
    l_people    pls_integer;
    l_person_id number;
    l_system    it_system.system_code%type;
    l_type      t_event_type;
    l_skip      varchar2(4000) := ',';
    l_event_id  number;
  begin
    select count(*) into l_people from person where status = 'ACTIVE';
    if l_people < c_min_people then
      l_event_id := execute_event(load_type('CITY', 'MOVED_IN'), null);
      return;
    end if;

    l_person_id := city_util_pkg.random_person;
    l_system    := random_system;
    for i in 1 .. c_max_attempts loop
      l_type := random_event_type(l_system, l_skip);
      exit when l_type.event_type is null;            -- nothing left that applies
      l_event_id := execute_event(l_type, l_person_id);
      exit when l_event_id is not null;
      l_skip := l_skip || l_type.event_type || ',';   -- did not apply, roll again without it
    end loop;
  end one_event;

  procedure tick(p_events in pls_integer default 1) is
  begin
    for i in 1 .. nvl(p_events, 1) loop
      one_event;
      commit;
    end loop;
  end tick;

  function run_event(p_system_code in varchar2,
                     p_event_type  in varchar2,
                     p_person_id   in number default null) return number is
    l_event_id number;
  begin
    l_event_id := execute_event(load_type(p_system_code, p_event_type),
                                nvl(p_person_id, city_util_pkg.random_person));
    commit;
    return l_event_id;
  end run_event;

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
