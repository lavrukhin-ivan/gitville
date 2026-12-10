-- Shared helpers for the simulator and for event actions.
--
-- Action contract. Every event_type.action is a procedure with this signature:
--
--   procedure <name>(p_person_id in out number,    -- the citizen; an action may replace it (e.g. move-in)
--                    p_amount    in     number,    -- rolled between min_amount and max_amount, or null
--                    p_details   out    varchar2,  -- human-readable outcome, stored in city_event.details
--                    p_payload   out    varchar2); -- optional JSON text, stored in city_event.payload
--
-- If the event makes no sense for this citizen (no account yet, already has one...),
-- call raise_not_applicable: the simulator rolls another event type instead.
-- Any other error is logged as a FAILED event. Actions must not commit.
create or replace package city_util_pkg as

  c_not_applicable constant pls_integer := -20100;
  not_applicable   exception;
  pragma exception_init(not_applicable, -20100);

  procedure raise_not_applicable(p_reason in varchar2);

  -- A random active citizen, or null.
  function random_person(p_exclude in number default null) return number;

  function person_name(p_person_id in number) return varchar2;

  -- 'OK' if an event_type.action names an existing GV_CITY procedure, else 'MISSING'.
  -- Runs with GV_CITY's rights, so the answer is the same whoever asks.
  function action_status(p_action in varchar2) return varchar2;

end city_util_pkg;
/
