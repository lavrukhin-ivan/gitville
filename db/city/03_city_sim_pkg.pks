-- The city's heartbeat. Each tick picks a citizen and an IT system and lets
-- something happen between them. Every outcome is recorded in city_event.
create or replace package city_sim_pkg as

  -- Generates p_events events. Each event is committed on its own.
  procedure tick(p_events in pls_integer default 1);

  -- A new random citizen moves into Gitville. Returns person_id.
  function move_in return number;

  -- Runs tick(p_events) every p_interval_minutes in the background.
  procedure start_job(p_interval_minutes in pls_integer default 5,
                      p_events           in pls_integer default 1);
  procedure stop_job;

end city_sim_pkg;
/
