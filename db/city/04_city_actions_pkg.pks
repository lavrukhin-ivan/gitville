-- Actions for CITY event types. Signature: see city_util_pkg.
create or replace package city_actions_pkg as
  procedure move_in (p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
  procedure relocate(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2);
end city_actions_pkg;
/
