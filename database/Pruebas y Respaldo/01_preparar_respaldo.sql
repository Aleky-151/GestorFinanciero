ALTER SESSION SET CONTAINER = XEPDB1;

CREATE OR REPLACE DIRECTORY dir_respaldo AS 'C:\proyectoFinanzas\respaldo';

GRANT READ, WRITE ON DIRECTORY dir_respaldo TO financista;

SELECT directory_name, directory_path FROM dba_directories WHERE directory_name = 'DIR_RESPALDO';
