SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET CONTAINER = XEPDB1;

DECLARE
  v_o NUMBER; v_r NUMBER; v_dif NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE(RPAD('TABLA', 32) || RPAD('ORIGEN', 12) || RPAD('RESTAURADO', 12) || 'ESTADO');
  FOR t IN (SELECT table_name FROM dba_tables
             WHERE owner = 'FINANCISTA' AND temporary = 'N'
             ORDER BY table_name) LOOP
    EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM FINANCISTA."'      || t.table_name || '"' INTO v_o;
    BEGIN
      EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM FINANCISTA_REST."' || t.table_name || '"' INTO v_r;
    EXCEPTION WHEN OTHERS THEN v_r := -1;
    END;
    IF v_o <> v_r THEN v_dif := v_dif + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(RPAD(t.table_name, 32) || RPAD(v_o, 12) || RPAD(v_r, 12)
                         || CASE WHEN v_o = v_r THEN 'OK' ELSE 'DIFERENTE' END);
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Tablas con diferencias: ' || v_dif);
END;
/

SELECT object_type, COUNT(*) AS total,
       SUM(CASE WHEN status = 'VALID' THEN 1 ELSE 0 END) AS validos
  FROM dba_objects
 WHERE owner = 'FINANCISTA_REST'
   AND object_type IN ('PACKAGE','PACKAGE BODY','TRIGGER','TYPE','PROCEDURE','INDEX')
 GROUP BY object_type
 ORDER BY object_type;
 
-- DROP USER FINANCISTA_REST CASCADE;
