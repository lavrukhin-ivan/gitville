create or replace package body city_actions_pkg as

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

  procedure move_in(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_first    person.first_name%type := pick(g_first_names);
    l_last     person.last_name%type  := pick(g_last_names);
    l_district person.district%type   := pick(g_districts);
  begin
    insert into person (first_name, last_name, birth_date, district)
    values (l_first, l_last, trunc(sysdate - dbms_random.value(18 * 365, 80 * 365)), l_district)
    returning person_id into p_person_id;

    p_details := l_first || ' ' || l_last || ' moved into ' || l_district;
    p_payload := json_object('district' value l_district);
  end move_in;

  procedure relocate(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_old person.district%type;
    l_new person.district%type;
  begin
    select district into l_old from person where person_id = p_person_id for update;
    loop
      l_new := pick(g_districts);
      exit when l_new != l_old;
    end loop;
    update person set district = l_new where person_id = p_person_id;

    p_details := 'Moved from ' || l_old || ' to ' || l_new;
    p_payload := json_object('from' value l_old, 'to' value l_new);
  end relocate;

end city_actions_pkg;
/
