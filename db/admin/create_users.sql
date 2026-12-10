-- Run as SYSDBA. Creates (or updates passwords of) the Gitville schemas.
-- Substitution variables: pdb, city_pw, bank_pw
alter session set container = &pdb;

declare
  procedure ensure_user(p_user in varchar2, p_pw in varchar2) is
    l_cnt pls_integer;
  begin
    select count(*) into l_cnt from dba_users where username = p_user;
    if l_cnt = 0 then
      execute immediate 'create user ' || p_user || ' identified by "' || p_pw || '"'
                     || ' default tablespace users quota unlimited on users';
    else
      execute immediate 'alter user ' || p_user || ' identified by "' || p_pw || '" account unlock';
    end if;
  end;
begin
  ensure_user('GV_CITY', '&city_pw');
  ensure_user('GV_BANK', '&bank_pw');
end;
/

grant create session, create table, create view, create sequence, create procedure to gv_city, gv_bank;
grant create job to gv_city;
