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
