-- The city's heartbeat. Each tick picks a citizen, an IT system (it_system.weight)
-- and an event type of that system (event_type.weight), then runs the type's action.
-- Every outcome is recorded in city_event.
create or replace package city_sim_pkg as

  -- Generates p_events events. Each event is committed on its own.
  procedure tick(p_events in pls_integer default 1);

  -- Runs one specific event type now, e.g. run_event('BANK', 'SALARY'). Returns event_id.
  -- Handy for testing a new action. p_person_id defaults to a random citizen.
  function run_event(p_system_code in varchar2,
                     p_event_type  in varchar2,
                     p_person_id   in number default null) return number;

  -- Runs tick(p_events) every p_interval_minutes in the background.
  procedure start_job(p_interval_minutes in pls_integer default 5,
                      p_events           in pls_integer default 1);
  procedure stop_job;

end city_sim_pkg;
/
