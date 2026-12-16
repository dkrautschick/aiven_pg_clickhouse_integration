-- Path 3: do not wait for the timer. Refresh now, wait until it is done, look at the copy.
SYSTEM REFRESH VIEW beer.p3_refresh;
SYSTEM WAIT VIEW beer.p3_refresh;

SELECT count() FROM beer.p3_copy;

-- You wrote MergeTree. What is it on Aiven?
SELECT engine FROM system.tables WHERE database = 'beer' AND name = 'p3_copy';
