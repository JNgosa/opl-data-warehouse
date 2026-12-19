/*
00_server_setup.sql
Purpose : One-off server settings needed for this project.
Run     : Once, as root. Only needs re-running on a fresh MySQL install.
*/

-- Check the current setting (OFF = MySQL won't load files from your PC), run this again to see if its on
SHOW GLOBAL VARIABLES LIKE 'local_infile';

-- Turn on local file loading; PERSIST keeps it on after a restart
SET PERSIST local_infile = 1;

