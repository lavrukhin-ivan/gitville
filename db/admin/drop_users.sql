-- Run as SYSDBA. Removes all Gitville schemas and their data. Bank first: it depends on city.
alter session set container = &pdb;

declare
  procedure drop_user(p_user in varchar2) is
  begin
    execute immediate 'drop user ' || p_user || ' cascade';
  exception
    when others then
      if sqlcode != -1918 then raise; end if; -- ORA-01918: user does not exist
  end;
begin
  drop_user('GV_BANK');
  drop_user('GV_CITY');
end;
/
