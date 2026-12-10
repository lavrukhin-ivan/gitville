-- Fails the install if any object in the current schema has compilation errors.
declare
  l_msg varchar2(4000);
begin
  select listagg(name || ' ' || type || ' line ' || line || ': ' || text, chr(10) on overflow truncate)
           within group (order by name, type, sequence)
    into l_msg
    from user_errors
   where attribute = 'ERROR';
  if l_msg is not null then
    raise_application_error(-20999, 'Compilation errors:' || chr(10) || substr(l_msg, 1, 3900));
  end if;
end;
/
