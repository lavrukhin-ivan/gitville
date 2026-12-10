-- Human-readable lists.

create or replace view v_event_feed as
select e.event_id,
       e.occurred_at,
       p.first_name || ' ' || p.last_name as person,
       e.system_code,
       e.event_type,
       e.status,
       e.details
  from city_event e
  join person p on p.person_id = e.person_id;

create or replace view v_citizens as
select p.person_id,
       p.first_name || ' ' || p.last_name           as name,
       trunc(months_between(sysdate, p.birth_date) / 12) as age,
       p.district,
       p.status,
       p.moved_in_at,
       (select count(*) from city_event e where e.person_id = p.person_id) as events
  from person p;

-- Effective chances, and whether each action procedure actually exists.
-- (Chances are before skips: an action that does not apply to the picked citizen is re-rolled.)
create or replace view v_event_types as
with sys as (
  select system_code,
         ratio_to_report(case when is_active then weight else 0 end) over () as part
    from it_system
), typ as (
  select t.*,
         ratio_to_report(case when t.is_active then t.weight else 0 end)
           over (partition by t.system_code) as part
    from event_type t
)
select t.system_code,
       t.event_type,
       t.description,
       t.weight,
       round(100 * t.part, 1)           as pct_in_system,
       round(100 * t.part * s.part, 1) as pct_overall,
       t.min_amount,
       t.max_amount,
       t.action,
       t.is_active,
       case when exists (select 1 from user_procedures p
                          where p.object_name || '.' || p.procedure_name = upper(t.action))
            then 'OK' else 'MISSING' end as action_status
  from typ t
  join sys s on s.system_code = t.system_code;
