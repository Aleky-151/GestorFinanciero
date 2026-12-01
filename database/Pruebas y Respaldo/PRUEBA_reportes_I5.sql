SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET CURRENT_SCHEMA = FINANCISTA;

DECLARE
  v_cli      NUMBER;
  v_desde    DATE := ADD_MONTHS(TRUNC(SYSDATE), -12);
  v_hasta    DATE := TRUNC(SYSDATE) + 1 - 1/86400;
  v_cur      SYS_REFCURSOR;
  v_fallas   NUMBER := 0;
  v_pruebas  NUMBER := 0;
  v_huella0  VARCHAR2(600);

  FUNCTION huella RETURN VARCHAR2 IS
    v VARCHAR2(600);
  BEGIN
    SELECT (SELECT COUNT(*) || ':' || NVL(SUM(saldo), 0) FROM cuentas)      || '|' ||
           (SELECT COUNT(*) || ':' || NVL(SUM(monto), 0) FROM movimientos)  || '|' ||
           (SELECT COUNT(*) || ':' || NVL(SUM(saldo), 0) FROM metas)        || '|' ||
           (SELECT COUNT(*) || ':' || NVL(SUM(monto), 0) FROM aportes_meta)
      INTO v FROM dual;
    RETURN v;
  END huella;

  PROCEDURE ok(p_nombre VARCHAR2, p_detalle VARCHAR2) IS
  BEGIN
    v_pruebas := v_pruebas + 1;
    DBMS_OUTPUT.PUT_LINE('OK     ' || RPAD(p_nombre, 42) || p_detalle);
  END ok;

  PROCEDURE falla(p_nombre VARCHAR2, p_detalle VARCHAR2) IS
  BEGIN
    v_pruebas := v_pruebas + 1;
    v_fallas  := v_fallas + 1;
    DBMS_OUTPUT.PUT_LINE('FALLA  ' || RPAD(p_nombre, 42) || p_detalle);
  END falla;

  PROCEDURE probar_t(p_proc VARCHAR2, p_cod NUMBER) IS
    v_c     INTEGER;
    v_n     INTEGER;
    v_desc  DBMS_SQL.DESC_TAB;
    v_filas NUMBER := 0;
    v_dummy VARCHAR2(4000);
  BEGIN
    EXECUTE IMMEDIATE 'BEGIN PKG_REP_I5.' || p_proc || '(:1, :2, :3, :4); END;'
      USING IN p_cod, IN v_desde, IN v_hasta, OUT v_cur;
    v_c := DBMS_SQL.TO_CURSOR_NUMBER(v_cur);
    DBMS_SQL.DESCRIBE_COLUMNS(v_c, v_n, v_desc);
    FOR i IN 1 .. v_n LOOP
      DBMS_SQL.DEFINE_COLUMN(v_c, i, v_dummy, 4000);
    END LOOP;
    WHILE DBMS_SQL.FETCH_ROWS(v_c) > 0 LOOP
      v_filas := v_filas + 1;
    END LOOP;
    DBMS_SQL.CLOSE_CURSOR(v_c);
    ok(p_proc, 'cliente=' || p_cod || ' columnas=' || v_n || ' filas=' || v_filas);
  EXCEPTION
    WHEN OTHERS THEN
      falla(p_proc, 'cliente=' || p_cod || ' -> ' || SUBSTR(SQLERRM, 1, 120));
  END probar_t;

  PROCEDURE probar_x(p_proc VARCHAR2, p_cod NUMBER) IS
    v_txt CLOB;
  BEGIN
    EXECUTE IMMEDIATE 'BEGIN PKG_REP_I5.' || p_proc || '(:1, :2, :3, :4); END;'
      USING IN p_cod, IN v_desde, IN v_hasta, OUT v_txt;
    IF v_txt IS NULL OR DBMS_LOB.GETLENGTH(v_txt) < 20 THEN
      falla(p_proc, 'cliente=' || p_cod || ' -> texto vacio');
    ELSE
      ok(p_proc, 'cliente=' || p_cod || ' caracteres=' || DBMS_LOB.GETLENGTH(v_txt));
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      falla(p_proc, 'cliente=' || p_cod || ' -> ' || SUBSTR(SQLERRM, 1, 120));
  END probar_x;

  PROCEDURE todos(p_cod NUMBER) IS
  BEGIN
    FOR r IN (SELECT column_value AS nombre
                FROM TABLE(SYS.ODCIVARCHAR2LIST(
                       'REP_APORTES_POR_MES', 'REP_METAS_MULTICUENTA', 'REP_PATRIMONIO_CAT',
                       'REP_FLUJO_CAJA_PROY', 'REP_COMPARATIVO_MES_CAT',
                       'REP_SCORE_SALUD', 'REP_HIST_ESTADO_METAS'))) LOOP
      probar_t(r.nombre || '_T', p_cod);
      probar_x(r.nombre || '_X', p_cod);
    END LOOP;
  END todos;

BEGIN
  BEGIN
    SELECT cod_cliente INTO v_cli FROM usuario WHERE usuario = 'demo';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      SELECT MIN(cod_cliente) INTO v_cli FROM cliente;
  END;
  DBMS_OUTPUT.PUT_LINE('Cliente de prueba: ' || v_cli);
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 78, '='));

  v_huella0 := huella;

  -- 1. Ejecucion con cliente con datos y cliente sin datos
  DBMS_OUTPUT.PUT_LINE('--- 1. Ejecucion de los 14 procedimientos (cliente con datos) ---');
  todos(v_cli);
  DBMS_OUTPUT.PUT_LINE('--- 1b. Cliente sin datos (-1): no debe fallar ---');
  todos(-1);

  -- 2. Solo lectura
  DBMS_OUTPUT.PUT_LINE('--- 2. Los reportes no modifican las tablas del sistema ---');
  IF huella = v_huella0 THEN
    ok('Solo lectura', 'huella de cuentas/movimientos/metas/aportes sin cambios');
  ELSE
    falla('Solo lectura', 'ALGUN REPORTE MODIFICO DATOS: ' || v_huella0 || ' -> ' || huella);
  END IF;

  -- 3. Validaciones cruzadas
  DBMS_OUTPUT.PUT_LINE('--- 3. Validaciones cruzadas contra SQL independiente ---');
  DECLARE
    v_cat   VARCHAR2(50);
    v_cant  NUMBER; v_total NUMBER; v_prom NUMBER; v_max NUMBER; v_pct NUMBER;
    v_suma  NUMBER := 0;
    v_esp   NUMBER;
  BEGIN
    PKG_REP_I5.REP_PATRIMONIO_CAT_T(v_cli, v_desde, v_hasta, v_cur);
    LOOP
      FETCH v_cur INTO v_cat, v_cant, v_total, v_prom, v_max, v_pct;
      EXIT WHEN v_cur%NOTFOUND;
      v_suma := v_suma + v_total;
    END LOOP;
    CLOSE v_cur;
    SELECT NVL(SUM(saldo), 0) INTO v_esp FROM cuentas WHERE cod_cliente = v_cli;
    IF v_suma = v_esp THEN
      ok('Patrimonio por categoria = SUM(cuentas.saldo)', TO_CHAR(v_suma));
    ELSE
      falla('Patrimonio por categoria', 'reporte=' || v_suma || ' esperado=' || v_esp);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    falla('Patrimonio por categoria', SUBSTR(SQLERRM, 1, 120));
  END;

  DECLARE
    v_mes VARCHAR2(7);
    v_ca NUMBER; v_cr NUMBER; v_ta NUMBER; v_tr NUMBER; v_neto NUMBER;
    v_pa NUMBER; v_mm NUMBER; v_pp NUMBER;
    v_suma NUMBER := 0;
    v_esp  NUMBER;
  BEGIN
    PKG_REP_I5.REP_APORTES_POR_MES_T(v_cli, v_desde, v_hasta, v_cur);
    LOOP
      FETCH v_cur INTO v_mes, v_ca, v_cr, v_ta, v_tr, v_neto, v_pa, v_mm, v_pp;
      EXIT WHEN v_cur%NOTFOUND;
      v_suma := v_suma + v_ta;
    END LOOP;
    CLOSE v_cur;
    SELECT NVL(SUM(monto), 0) INTO v_esp
      FROM aportes_meta WHERE tipo = 'A' AND fecha BETWEEN v_desde AND v_hasta;
    IF v_suma = v_esp THEN
      ok('Aportes por mes = SUM(aportes tipo A)', TO_CHAR(v_suma));
    ELSE
      falla('Aportes por mes', 'reporte=' || v_suma || ' esperado=' || v_esp);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    falla('Aportes por mes', SUBSTR(SQLERRM, 1, 120));
  END;

  DECLARE
    v_sc NUMBER;
  BEGIN
    v_sc := PKG_REP_I5.fn_score_salud(v_cli, v_desde, v_hasta);
    IF v_sc BETWEEN 0 AND 100 THEN
      ok('Score de salud dentro de 0-100', TO_CHAR(v_sc));
    ELSE
      falla('Score de salud', 'fuera de rango: ' || v_sc);
    END IF;
    v_sc := PKG_REP_I5.fn_score_salud(-1, v_desde, v_hasta);
    IF v_sc = 15 THEN
      ok('Score cliente sin datos = 15 (metas neutral)', TO_CHAR(v_sc));
    ELSE
      falla('Score cliente sin datos', 'esperado=15 obtenido=' || v_sc);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    falla('Score de salud', SUBSTR(SQLERRM, 1, 120));
  END;

  -- 4. Registro en REPORTES
  DBMS_OUTPUT.PUT_LINE('--- 4. Registro en la tabla REPORTES ---');
  DECLARE
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM reportes WHERE paquete = 'PKG_REP_I5';
    IF v_n = 14 THEN ok('Filas en REPORTES (7 reportes x T/X)', TO_CHAR(v_n));
    ELSE falla('Filas en REPORTES', 'esperadas=14 encontradas=' || v_n); END IF;

    SELECT COUNT(*) INTO v_n FROM reportes r
     WHERE r.paquete = 'PKG_REP_I5'
       AND NOT EXISTS (SELECT 1 FROM all_procedures p
                        WHERE p.owner = 'FINANCISTA' AND p.object_name = r.paquete
                          AND p.procedure_name = r.procedimiento);
    IF v_n = 0 THEN ok('Procedimientos registrados existen en el paquete', '0 huerfanos');
    ELSE falla('Procedimientos huerfanos en REPORTES', TO_CHAR(v_n)); END IF;
  END;

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 78, '='));
  DBMS_OUTPUT.PUT_LINE('Pruebas: ' || v_pruebas || '   Fallas: ' || v_fallas);
  IF v_fallas > 0 THEN
    DBMS_OUTPUT.PUT_LINE('RESULTADO: HAY FALLAS. Avisar al dueño del reporte (no corregir reportes ajenos).');
  ELSE
    DBMS_OUTPUT.PUT_LINE('RESULTADO: TODO OK');
  END IF;
END;
/

-- Estado de compilacion de los objetos I5
SELECT object_name, object_type, status
  FROM all_objects
 WHERE owner = 'FINANCISTA'
   AND (object_name LIKE '%\_I5\_%' ESCAPE '\' OR object_name = 'PKG_REP_I5')
 ORDER BY object_type, object_name;
