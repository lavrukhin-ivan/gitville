create or replace package body city_util_pkg as

  procedure raise_not_applicable(p_reason in varchar2) is
  begin
    raise_application_error(c_not_applicable, p_reason);
  end raise_not_applicable;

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
  exception
    when no_data_found then
      return 'citizen #' || p_person_id;
  end person_name;

  function action_status(p_action in varchar2) return varchar2 is
    l_cnt pls_integer;
  begin
    -- In definer-rights code USER_ views describe the package owner, not the caller.
    select count(*) into l_cnt
      from user_procedures
     where object_name || '.' || procedure_name = upper(p_action);
    return case when l_cnt > 0 then 'OK' else 'MISSING' end;
  end action_status;

end city_util_pkg;
/
