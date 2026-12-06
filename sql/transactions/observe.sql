-- observe.sql: run in session O while session B is waiting
SELECT pid, application_name, state, wait_event_type, wait_event,
FROM pg_stat_activity
WHERE application_name IN ('baza_A', 'baza_B')
ORDER BY application_name;