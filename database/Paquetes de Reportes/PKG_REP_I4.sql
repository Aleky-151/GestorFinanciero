ALTER SESSION SET CURRENT_SCHEMA = FINANCISTA;

/*===============================================
    ESPECIFICACIÓN DE PKG_REP_I4 (8 REPORTES)
===============================================*/
CREATE OR REPLACE PACKAGE PKG_REP_I4 AS

  -- Funciones auxiliares para los reportes complejos (Cs)
  FUNCTION fn_limite_atipico(
    p_cod_cliente  IN NUMBER,
    p_id_categoria IN NUMBER
  ) RETURN NUMBER;

  FUNCTION fn_saldo_recalculado(
    p_id_cuenta IN NUMBER
  ) RETURN NUMBER;

  -- 1. Básico (N.º 10): Top 10 movimientos de mayor monto
  PROCEDURE REP_TOP10_MOVIMIENTOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_TOP10_MOVIMIENTOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 2. Específico (N.º 13): Meses donde el gasto superó su promedio de 6 meses
  PROCEDURE REP_GASTO_SOBRE_PROMEDIO_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_GASTO_SOBRE_PROMEDIO_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 3. Específico (N.º 14): Estado de cuenta con saldo acumulado
  PROCEDURE REP_ESTADO_CUENTA_ACUM_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_ESTADO_CUENTA_ACUM_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 4. Específico (N.º 20): Meses con déficit financiero por cliente
  PROCEDURE REP_MESES_DEFICIT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_MESES_DEFICIT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 5. Complejo (N.º 25): Detección de gastos atípicos por categoría
  PROCEDURE REP_GASTOS_ATIPICOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_GASTOS_ATIPICOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 6. Complejo (N.º 27): Conciliación de saldos y detección de descuadres
  PROCEDURE REP_CONCILIACION_SALDOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_CONCILIACION_SALDOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 7. Control (N.º 32): Auditoría de movimientos (valores antes y después)
  PROCEDURE REP_AUDITORIA_MOVIMIENTOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_AUDITORIA_MOVIMIENTOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 8. Control (N.º 35): Resumen de operaciones por sentencia (Compound Trigger)
  PROCEDURE REP_RESUMEN_LOTES_MOV_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_RESUMEN_LOTES_MOV_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

END PKG_REP_I4;
/

/*===============================================
    CUERPO DE PKG_REP_I4
===============================================*/
CREATE OR REPLACE PACKAGE BODY PKG_REP_I4 AS

  -- Función auxiliar 1: Calcula el umbral atípico (Media + 2 * Desv. Estándar)
  FUNCTION fn_limite_atipico(
    p_cod_cliente  IN NUMBER,
    p_id_categoria IN NUMBER
  ) RETURN NUMBER IS
    v_limite NUMBER := 0;
  BEGIN
    SELECT ROUND(NVL(AVG(m.monto), 0) + 2 * NVL(STDDEV(m.monto), 0), 2)
      INTO v_limite
      FROM movimientos m
      JOIN cuentas c ON c.id_cuenta = m.id_cuenta
      JOIN gastos g  ON g.id_movimiento = m.id_movimiento
     WHERE c.cod_cliente  = p_cod_cliente
       AND g.id_categoria = p_id_categoria
       AND m.tipo = 'G';

    RETURN NVL(v_limite, 0);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 0;
  END fn_limite_atipico;

  -- Función auxiliar 2: Recalcula el saldo real de una cuenta desde sus movimientos
  FUNCTION fn_saldo_recalculado(
    p_id_cuenta IN NUMBER
  ) RETURN NUMBER IS
    v_movs   NUMBER := 0;
    v_transf NUMBER := 0;
    v_aport  NUMBER := 0;
  BEGIN
    SELECT NVL(SUM(CASE WHEN tipo = 'I' THEN monto ELSE -monto END), 0)
      INTO v_movs
      FROM movimientos
     WHERE id_cuenta = p_id_cuenta;

    SELECT NVL(SUM(CASE WHEN id_cuentades = p_id_cuenta THEN monto ELSE -monto END), 0)
      INTO v_transf
      FROM transferencias
     WHERE id_cuentaog = p_id_cuenta OR id_cuentades = p_id_cuenta;

    SELECT NVL(SUM(CASE WHEN tipo = 'R' THEN monto ELSE -monto END), 0)
      INTO v_aport
      FROM aportes_meta
     WHERE id_cuenta = p_id_cuenta;

    RETURN ROUND(v_movs + v_transf + v_aport, 2);
  END fn_saldo_recalculado;

  /*---------------------------------------------------------------
    1. BÁSICO (N.º 10): Top 10 movimientos de mayor monto
  ---------------------------------------------------------------*/
  PROCEDURE REP_TOP10_MOVIMIENTOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT ROW_NUMBER() OVER (ORDER BY monto DESC, fecha DESC) AS puesto,
             id_movimiento,
             CASE tipo WHEN 'I' THEN 'Ingreso' ELSE 'Gasto' END  AS tipo_movimiento,
             fecha,
             NVL(TRIM(descripcion), 'Sin descripción')           AS descripcion,
             monto
        FROM movimientos
       ORDER BY monto DESC, fecha DESC
       FETCH FIRST 10 ROWS ONLY;
  END REP_TOP10_MOVIMIENTOS_T;

  PROCEDURE REP_TOP10_MOVIMIENTOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_top IS
      SELECT ROW_NUMBER() OVER (ORDER BY monto DESC, fecha DESC) AS puesto,
             id_movimiento,
             CASE tipo WHEN 'I' THEN 'Ingreso' ELSE 'Gasto' END  AS tipo_movimiento,
             fecha,
             NVL(TRIM(descripcion), 'Sin descripción')           AS descripcion,
             monto
        FROM movimientos
       ORDER BY monto DESC, fecha DESC
       FETCH FIRST 10 ROWS ONLY;

    v_hay_datos BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Top 10 movimientos de mayor monto', '')
            || pkg_rep_util.separador;

    FOR r IN c_top LOOP
      v_hay_datos := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Puesto #' || TO_CHAR(r.puesto), r.tipo_movimiento)
              || pkg_rep_util.linea('  Descripción', r.descripcion)
              || pkg_rep_util.linea('  Fecha', TO_CHAR(r.fecha, 'DD/MM/YYYY'))
              || pkg_rep_util.linea('  Monto', pkg_rep_util.monto(r.monto))
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay_datos THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No existen movimientos registrados.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_TOP10_MOVIMIENTOS_X;

  /*---------------------------------------------------------------
    2. ESPECÍFICO (N.º 13): Gasto mensual mayor al promedio de 6 meses
  ---------------------------------------------------------------*/
  PROCEDURE REP_GASTO_SOBRE_PROMEDIO_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      WITH gasto_mensual AS (
        SELECT c.cod_cliente,
               TRUNC(m.fecha, 'MM') AS mes,
               SUM(m.monto)         AS gasto_mes
          FROM movimientos m
          JOIN cuentas c ON c.id_cuenta = m.id_cuenta
         WHERE c.cod_cliente = p_cod_cliente
           AND m.tipo = 'G'
         GROUP BY c.cod_cliente, TRUNC(m.fecha, 'MM')
      ),
      comparativa AS (
        SELECT gm.mes,
               TO_CHAR(gm.mes, 'YYYY-MM') AS periodo,
               gm.gasto_mes,
               (SELECT ROUND(AVG(gm2.gasto_mes), 2)
                  FROM gasto_mensual gm2
                 WHERE gm2.cod_cliente = gm.cod_cliente
                   AND gm2.mes BETWEEN ADD_MONTHS(gm.mes, -6) AND ADD_MONTHS(gm.mes, -1)) AS prom_6_meses
          FROM gasto_mensual gm
      )
      SELECT periodo,
             gasto_mes,
             prom_6_meses,
             ROUND(gasto_mes - prom_6_meses, 2) AS exceso_monto,
             ROUND((gasto_mes - prom_6_meses) / NULLIF(prom_6_meses, 0) * 100, 2) AS exceso_pct
        FROM comparativa
       WHERE prom_6_meses IS NOT NULL
         AND gasto_mes > prom_6_meses
       ORDER BY mes DESC;
  END REP_GASTO_SOBRE_PROMEDIO_T;

  PROCEDURE REP_GASTO_SOBRE_PROMEDIO_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_exc IS
      WITH gasto_mensual AS (
        SELECT c.cod_cliente,
               TRUNC(m.fecha, 'MM') AS mes,
               SUM(m.monto)         AS gasto_mes
          FROM movimientos m
          JOIN cuentas c ON c.id_cuenta = m.id_cuenta
         WHERE c.cod_cliente = p_cod_cliente
           AND m.tipo = 'G'
         GROUP BY c.cod_cliente, TRUNC(m.fecha, 'MM')
      ),
      comparativa AS (
        SELECT gm.mes,
               TO_CHAR(gm.mes, 'YYYY-MM') AS periodo,
               gm.gasto_mes,
               (SELECT ROUND(AVG(gm2.gasto_mes), 2)
                  FROM gasto_mensual gm2
                 WHERE gm2.cod_cliente = gm.cod_cliente
                   AND gm2.mes BETWEEN ADD_MONTHS(gm.mes, -6) AND ADD_MONTHS(gm.mes, -1)) AS prom_6_meses
          FROM gasto_mensual gm
      )
      SELECT periodo,
             gasto_mes,
             prom_6_meses,
             ROUND(gasto_mes - prom_6_meses, 2) AS exceso_monto,
             ROUND((gasto_mes - prom_6_meses) / NULLIF(prom_6_meses, 0) * 100, 2) AS exceso_pct
        FROM comparativa
       WHERE prom_6_meses IS NOT NULL
         AND gasto_mes > prom_6_meses
       ORDER BY mes DESC;

    v_hay_datos BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Meses con gasto superior al promedio (6m)', '')
            || pkg_rep_util.separador;

    FOR r IN c_exc LOOP
      v_hay_datos := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Periodo', r.periodo)
              || pkg_rep_util.linea('  Gasto del mes', pkg_rep_util.monto(r.gasto_mes))
              || pkg_rep_util.linea('  Promedio 6m previos', pkg_rep_util.monto(r.prom_6_meses))
              || pkg_rep_util.linea('  Exceso', pkg_rep_util.monto(r.exceso_monto) || ' (+' || TO_CHAR(r.exceso_pct) || '%)')
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay_datos THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No se registraron meses por encima del promedio.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_GASTO_SOBRE_PROMEDIO_X;

  /*---------------------------------------------------------------
    3. ESPECÍFICO (N.º 14): Estado de cuenta con saldo acumulado
  ---------------------------------------------------------------*/
  PROCEDURE REP_ESTADO_CUENTA_ACUM_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
    v_desde DATE := NVL(p_desde, ADD_MONTHS(TRUNC(SYSDATE), -3));
    v_hasta DATE := NVL(p_hasta, TRUNC(SYSDATE));
  BEGIN
    OPEN p_cursor FOR
      SELECT c.nombre_cuenta,
             m.fecha,
             CASE m.tipo WHEN 'I' THEN 'Ingreso' ELSE 'Gasto' END AS tipo,
             NVL(m.descripcion, '-')                              AS descripcion,
             CASE WHEN m.tipo = 'I' THEN m.monto ELSE -m.monto END AS variacion,
             SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE -m.monto END)
               OVER (PARTITION BY c.id_cuenta ORDER BY m.fecha, m.id_movimiento) AS saldo_acumulado
        FROM movimientos m
        JOIN cuentas c ON c.id_cuenta = m.id_cuenta
       WHERE c.cod_cliente = p_cod_cliente
         AND m.fecha BETWEEN v_desde AND v_hasta
       ORDER BY c.nombre_cuenta, m.fecha, m.id_movimiento;
  END REP_ESTADO_CUENTA_ACUM_T;

  PROCEDURE REP_ESTADO_CUENTA_ACUM_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    v_desde DATE := NVL(p_desde, ADD_MONTHS(TRUNC(SYSDATE), -2));
    v_hasta DATE := NVL(p_hasta, TRUNC(SYSDATE));

    CURSOR c_est IS
      SELECT c.nombre_cuenta,
             m.fecha,
             CASE m.tipo WHEN 'I' THEN 'Ingreso' ELSE 'Gasto' END AS tipo,
             NVL(m.descripcion, '-')                              AS descripcion,
             CASE WHEN m.tipo = 'I' THEN m.monto ELSE -m.monto END AS variacion,
             SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE -m.monto END)
               OVER (PARTITION BY c.id_cuenta ORDER BY m.fecha, m.id_movimiento) AS saldo_acumulado
        FROM movimientos m
        JOIN cuentas c ON c.id_cuenta = m.id_cuenta
       WHERE c.cod_cliente = p_cod_cliente
         AND m.fecha BETWEEN v_desde AND v_hasta
       ORDER BY c.nombre_cuenta, m.fecha DESC, m.id_movimiento DESC
       FETCH FIRST 40 ROWS ONLY;

    v_hay_datos BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Estado de cuenta con saldo acumulado', '')
            || pkg_rep_util.linea('Desde', TO_CHAR(v_desde, 'DD/MM/YYYY'))
            || pkg_rep_util.linea('Hasta', TO_CHAR(v_hasta, 'DD/MM/YYYY'))
            || pkg_rep_util.separador;

    FOR r IN c_est LOOP
      v_hay_datos := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea(TO_CHAR(r.fecha, 'DD/MM/YYYY') || ' | ' || r.nombre_cuenta, r.tipo)
              || pkg_rep_util.linea('  Detalle', r.descripcion)
              || pkg_rep_util.linea('  Monto movimiento', pkg_rep_util.monto(r.variacion))
              || pkg_rep_util.linea('  Saldo acumulado', pkg_rep_util.monto(r.saldo_acumulado))
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay_datos THEN
      p_texto := p_texto
              || pkg_rep_util.linea('Sin movimientos en el periodo seleccionado.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_ESTADO_CUENTA_ACUM_X;

  /*---------------------------------------------------------------
    4. ESPECÍFICO (N.º 20): Meses con déficit por cliente
  ---------------------------------------------------------------*/
  PROCEDURE REP_MESES_DEFICIT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT TO_CHAR(m.fecha, 'YYYY-MM')                                    AS periodo,
             SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE 0 END)            AS total_ingresos,
             SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE 0 END)            AS total_gastos,
             SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE -m.monto END)     AS deficit_neto
        FROM movimientos m
        JOIN cuentas c ON c.id_cuenta = m.id_cuenta
       WHERE c.cod_cliente = p_cod_cliente
       GROUP BY TO_CHAR(m.fecha, 'YYYY-MM')
      HAVING SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE 0 END)
           < SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE 0 END)
       ORDER BY periodo DESC;
  END REP_MESES_DEFICIT_T;

  PROCEDURE REP_MESES_DEFICIT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_def IS
      SELECT TO_CHAR(m.fecha, 'YYYY-MM')                                    AS periodo,
             SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE 0 END)            AS total_ingresos,
             SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE 0 END)            AS total_gastos,
             SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE -m.monto END)     AS deficit_neto
        FROM movimientos m
        JOIN cuentas c ON c.id_cuenta = m.id_cuenta
       WHERE c.cod_cliente = p_cod_cliente
       GROUP BY TO_CHAR(m.fecha, 'YYYY-MM')
      HAVING SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE 0 END)
           < SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE 0 END)
       ORDER BY periodo DESC;

    v_hay_datos BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Meses con déficit (Gastos > Ingresos)', '')
            || pkg_rep_util.separador;

    FOR r IN c_def LOOP
      v_hay_datos := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Periodo', r.periodo)
              || pkg_rep_util.linea('  Total ingresos', pkg_rep_util.monto(r.total_ingresos))
              || pkg_rep_util.linea('  Total gastos', pkg_rep_util.monto(r.total_gastos))
              || pkg_rep_util.linea('  Déficit del mes', pkg_rep_util.monto(r.deficit_neto))
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay_datos THEN
      p_texto := p_texto
              || pkg_rep_util.linea('¡Excelente! No tienes meses con déficit.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_MESES_DEFICIT_X;

  /*---------------------------------------------------------------
    5. COMPLEJO (N.º 25): Detección de gastos atípicos
  ---------------------------------------------------------------*/
  PROCEDURE REP_GASTOS_ATIPICOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT cg.categoria,
             m.fecha,
             NVL(m.descripcion, '-')                               AS descripcion,
             m.monto                                               AS monto_gasto,
             PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria) AS umbral_atipico,
             ROUND(m.monto - PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria), 2) AS exceso
        FROM movimientos m
        JOIN cuentas c           ON c.id_cuenta     = m.id_cuenta
        JOIN gastos g            ON g.id_movimiento = m.id_movimiento
        JOIN categoria_gastos cg ON cg.id_categoria = g.id_categoria
       WHERE c.cod_cliente = p_cod_cliente
         AND m.tipo = 'G'
         AND m.monto > PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria)
       ORDER BY exceso DESC, m.fecha DESC;
  END REP_GASTOS_ATIPICOS_T;

  PROCEDURE REP_GASTOS_ATIPICOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_ati IS
      SELECT cg.categoria,
             m.fecha,
             NVL(m.descripcion, '-')                               AS descripcion,
             m.monto                                               AS monto_gasto,
             PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria) AS umbral_atipico,
             ROUND(m.monto - PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria), 2) AS exceso
        FROM movimientos m
        JOIN cuentas c           ON c.id_cuenta     = m.id_cuenta
        JOIN gastos g            ON g.id_movimiento = m.id_movimiento
        JOIN categoria_gastos cg ON cg.id_categoria = g.id_categoria
       WHERE c.cod_cliente = p_cod_cliente
         AND m.tipo = 'G'
         AND m.monto > PKG_REP_I4.fn_limite_atipico(c.cod_cliente, cg.id_categoria)
       ORDER BY exceso DESC, m.fecha DESC
       FETCH FIRST 25 ROWS ONLY;

    v_hay_datos BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Detección de gastos atípicos (> Media + 2 DE)', '')
            || pkg_rep_util.separador;

    FOR r IN c_ati LOOP
      v_hay_datos := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Categoría', r.categoria)
              || pkg_rep_util.linea('  Fecha / Detalle', TO_CHAR(r.fecha, 'DD/MM/YYYY') || ' - ' || r.descripcion)
              || pkg_rep_util.linea('  Monto registrado', pkg_rep_util.monto(r.monto_gasto))
              || pkg_rep_util.linea('  Umbral normal máx.', pkg_rep_util.monto(r.umbral_atipico))
              || pkg_rep_util.linea('  Exceso atípico', pkg_rep_util.monto(r.exceso))
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay_datos THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No se encontraron gastos atípicos fuera de rango.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_GASTOS_ATIPICOS_X;

  /*---------------------------------------------------------------
    6. COMPLEJO (N.º 27): Conciliación de saldos de cuentas
  ---------------------------------------------------------------*/
  PROCEDURE REP_CONCILIACION_SALDOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT c.id_cuenta,
             c.nombre_cuenta,
             NVL(c.saldo, 0)                            AS saldo_registrado,
             PKG_REP_I4.fn_saldo_recalculado(c.id_cuenta) AS saldo_calculado,
             NVL(c.saldo, 0) - PKG_REP_I4.fn_saldo_recalculado(c.id_cuenta) AS diferencia,
             CASE
               WHEN NVL(c.saldo, 0) = PKG_REP_I4.fn_saldo_recalculado(c.id_cuenta)
               THEN 'CUADRADO'
               ELSE 'DESCUADRE'
             END AS estado_conciliacion
        FROM cuentas c
       WHERE c.cod_cliente = p_cod_cliente
       ORDER BY c.id_cuenta;
  END REP_CONCILIACION_SALDOS_T;

  PROCEDURE REP_CONCILIACION_SALDOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_con IS
      SELECT c.id_cuenta,
             c.nombre_cuenta,
             NVL(c.saldo, 0)                            AS saldo_registrado,
             PKG_REP_I4.fn_saldo_recalculado(c.id_cuenta) AS saldo_calculado
        FROM cuentas c
       WHERE c.cod_cliente = p_cod_cliente
       ORDER BY c.id_cuenta;

    v_dif    NUMBER;
    v_estado VARCHAR2(20);
    v_hay    BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Conciliación de saldos de cuentas', '')
            || pkg_rep_util.separador;

    FOR r IN c_con LOOP
      v_hay    := TRUE;
      v_dif    := r.saldo_registrado - r.saldo_calculado;
      v_estado := CASE WHEN v_dif = 0 THEN 'CUADRADO' ELSE 'DESCUADRE DETECTADO' END;

      p_texto := p_texto
              || pkg_rep_util.linea('Cuenta', r.nombre_cuenta)
              || pkg_rep_util.linea('  Saldo en sistema', pkg_rep_util.monto(r.saldo_registrado))
              || pkg_rep_util.linea('  Saldo recalculado', pkg_rep_util.monto(r.saldo_calculado))
              || pkg_rep_util.linea('  Diferencia', pkg_rep_util.monto(v_dif))
              || pkg_rep_util.linea('  Estado', v_estado)
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('El cliente no tiene cuentas para conciliar.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_CONCILIACION_SALDOS_X;

  /*---------------------------------------------------------------
    7. CONTROL (N.º 32): Auditoría de movimientos (:OLD / :NEW)
  ---------------------------------------------------------------*/
  PROCEDURE REP_AUDITORIA_MOVIMIENTOS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT id_auditoria,
             TO_CHAR(fecha_evento, 'DD/MM/YYYY HH24:MI:SS') AS fecha_hora,
             usuario_bd,
             operacion,
             id_movimiento,
             monto_ant,
             monto_nue,
             NVL(desc_ant, '-') AS descripcion_antes,
             NVL(desc_nue, '-') AS descripcion_despues
        FROM AUD_I4_MOVIMIENTOS
       ORDER BY id_auditoria DESC
       FETCH FIRST 30 ROWS ONLY;
  END REP_AUDITORIA_MOVIMIENTOS_T;

  PROCEDURE REP_AUDITORIA_MOVIMIENTOS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_aud IS
      SELECT id_auditoria,
             TO_CHAR(fecha_evento, 'DD/MM/YYYY HH24:MI:SS') AS fecha_hora,
             usuario_bd,
             operacion,
             id_movimiento,
             monto_ant,
             monto_nue,
             NVL(desc_ant, '-') AS desc_ant,
             NVL(desc_nue, '-') AS desc_nue
        FROM AUD_I4_MOVIMIENTOS
       ORDER BY id_auditoria DESC
       FETCH FIRST 30 ROWS ONLY;

    v_hay BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Auditoría de movimientos (Trigger :OLD/:NEW)', '')
            || pkg_rep_util.separador;

    FOR r IN c_aud LOOP
      v_hay := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Evento #' || TO_CHAR(r.id_auditoria) || ' [' || r.operacion || ']', r.fecha_hora)
              || pkg_rep_util.linea('  ID Movimiento / Usuario', TO_CHAR(r.id_movimiento) || ' (' || r.usuario_bd || ')')
              || pkg_rep_util.linea('  Monto antes -> después', pkg_rep_util.monto(r.monto_ant) || ' -> ' || pkg_rep_util.monto(r.monto_nue))
              || pkg_rep_util.linea('  Detalle nuevo', r.desc_nue)
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No hay eventos registrados en la bitácora.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_AUDITORIA_MOVIMIENTOS_X;

  /*---------------------------------------------------------------
    8. CONTROL (N.º 35): Resumen de operaciones por sentencia
  ---------------------------------------------------------------*/
  PROCEDURE REP_RESUMEN_LOTES_MOV_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT id_lote,
             TO_CHAR(fecha_evento, 'DD/MM/YYYY HH24:MI:SS') AS fecha_hora,
             operacion,
             cantidad_filas,
             total_ingresos,
             total_gastos,
             usuario_bd
        FROM AUD_I4_RESUMEN_LOTE
       ORDER BY id_lote DESC
       FETCH FIRST 30 ROWS ONLY;
  END REP_RESUMEN_LOTES_MOV_T;

  PROCEDURE REP_RESUMEN_LOTES_MOV_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_lot IS
      SELECT id_lote,
             TO_CHAR(fecha_evento, 'DD/MM/YYYY HH24:MI:SS') AS fecha_hora,
             operacion,
             cantidad_filas,
             total_ingresos,
             total_gastos,
             usuario_bd
        FROM AUD_I4_RESUMEN_LOTE
       ORDER BY id_lote DESC
       FETCH FIRST 30 ROWS ONLY;

    v_hay BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Resumen por sentencia (Compound Trigger)', '')
            || pkg_rep_util.separador;

    FOR r IN c_lot LOOP
      v_hay := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Lote #' || TO_CHAR(r.id_lote) || ' [' || r.operacion || ']', r.fecha_hora)
              || pkg_rep_util.linea('  Filas afectadas', TO_CHAR(r.cantidad_filas))
              || pkg_rep_util.linea('  Total ingresos lote', pkg_rep_util.monto(r.total_ingresos))
              || pkg_rep_util.linea('  Total gastos lote', pkg_rep_util.monto(r.total_gastos))
              || pkg_rep_util.linea('  Usuario BD', r.usuario_bd)
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No hay lotes registrados por el trigger compuesto.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_RESUMEN_LOTES_MOV_X;

END PKG_REP_I4;
/

/*===============================================
  PERMISOS Y REGISTRO EN LA TABLA REPORTES
===============================================*/
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON FINANCISTA.PKG_REP_I4 TO APP_REPORTES';
EXCEPTION
  WHEN OTHERS THEN NULL; -- Si APP_REPORTES aún no existe, no falla
END;
/

DELETE FROM reportes WHERE paquete = 'PKG_REP_I4';

-- 1. Básico (B)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('B', 'Top 10 movimientos de mayor monto', 'Los 10 movimientos con los montos más altos registrados en la aplicación.', 'PKG_REP_I4', 'REP_TOP10_MOVIMIENTOS_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('B', 'Top 10 movimientos de mayor monto', 'Los 10 movimientos con los montos más altos registrados en la aplicación.', 'PKG_REP_I4', 'REP_TOP10_MOVIMIENTOS_X', 'N', 'S', 'N', 'X');

-- 2. Específico (E)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Gastos por encima del promedio', 'Meses en los que tu gasto superó el promedio de los 6 meses anteriores.', 'PKG_REP_I4', 'REP_GASTO_SOBRE_PROMEDIO_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Gastos por encima del promedio', 'Meses en los que tu gasto superó el promedio de los 6 meses anteriores.', 'PKG_REP_I4', 'REP_GASTO_SOBRE_PROMEDIO_X', 'N', 'S', 'N', 'X');

-- 3. Específico (E)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Estado de cuenta con saldo acumulado', 'Detalle cronológico de tus movimientos mostrando la evolución del saldo acumulado por cuenta.', 'PKG_REP_I4', 'REP_ESTADO_CUENTA_ACUM_T', 'S', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Estado de cuenta con saldo acumulado', 'Detalle cronológico de tus movimientos mostrando la evolución del saldo acumulado por cuenta.', 'PKG_REP_I4', 'REP_ESTADO_CUENTA_ACUM_X', 'S', 'S', 'N', 'X');

-- 4. Específico (E)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Meses con déficit financiero', 'Periodos mensuales donde tus gastos totales fueron mayores que tus ingresos.', 'PKG_REP_I4', 'REP_MESES_DEFICIT_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Meses con déficit financiero', 'Periodos mensuales donde tus gastos totales fueron mayores que tus ingresos.', 'PKG_REP_I4', 'REP_MESES_DEFICIT_X', 'N', 'S', 'N', 'X');

-- 5. Complejo (C)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Detección de gastos atípicos', 'Identifica gastos que superan la media más dos desviaciones estándar de su categoría.', 'PKG_REP_I4', 'REP_GASTOS_ATIPICOS_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Detección de gastos atípicos', 'Identifica gastos que superan la media más dos desviaciones estándar de su categoría.', 'PKG_REP_I4', 'REP_GASTOS_ATIPICOS_X', 'N', 'S', 'N', 'X');

-- 6. Complejo (C)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Conciliación de saldos de cuentas', 'Recalcula el saldo real de cada cuenta desde sus movimientos y detecta posibles descuadres.', 'PKG_REP_I4', 'REP_CONCILIACION_SALDOS_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Conciliación de saldos de cuentas', 'Recalcula el saldo real de cada cuenta desde sus movimientos y detecta posibles descuadres.', 'PKG_REP_I4', 'REP_CONCILIACION_SALDOS_X', 'N', 'S', 'N', 'X');

-- 7. Control (K)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Auditoría de cambios en movimientos', 'Bitácora de inserciones, ediciones y eliminaciones con valores antes y después.', 'PKG_REP_I4', 'REP_AUDITORIA_MOVIMIENTOS_T', 'N', 'N', 'S', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Auditoría de cambios en movimientos', 'Bitácora de inserciones, ediciones y eliminaciones con valores antes y después.', 'PKG_REP_I4', 'REP_AUDITORIA_MOVIMIENTOS_X', 'N', 'S', 'S', 'X');

-- 8. Control (K)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Resumen por sentencia en movimientos', 'Consolidado de operaciones capturadas por lote mediante Compound Trigger y tabla temporal.', 'PKG_REP_I4', 'REP_RESUMEN_LOTES_MOV_T', 'N', 'N', 'S', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Resumen por sentencia en movimientos', 'Consolidado de operaciones capturadas por lote mediante Compound Trigger y tabla temporal.', 'PKG_REP_I4', 'REP_RESUMEN_LOTES_MOV_X', 'N', 'S', 'S', 'X');

COMMIT;

-- Verificación de compilación y registro
SELECT object_name, object_type, status
  FROM all_objects
 WHERE owner = 'FINANCISTA'
   AND object_name = 'PKG_REP_I4';

SELECT id_reporte, categoria, nombre, procedimiento, activo
  FROM reportes
 WHERE paquete = 'PKG_REP_I4'
   AND activo = 'S'
 ORDER BY categoria, id_reporte;