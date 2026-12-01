ALTER SESSION SET CURRENT_SCHEMA = FINANCISTA;

/*
REPORTES
 8  REP_APORTES_POR_MES          Aportes y retiros de metas agrupados por mes (TO_CHAR + SUM)
 18 REP_METAS_MULTICUENTA        Metas con aportes desde mas de una cuenta (GROUP BY + HAVING COUNT(DISTINCT))
 19 REP_PATRIMONIO_CAT           Patrimonio por categoria de cuenta (JOIN + SUM + RATIO_TO_REPORT)
 24 REP_SCORE_SALUD              Score de salud financiera 0-100 (funcion con multiples criterios: ahorro, gastos fijos y metas)
 26 REP_FLUJO_CAJA_PROY          Flujo de caja proyectado a 3 meses (colecciones PL/SQL: nested table de objetos)
 29 REP_COMPARATIVO_MES_CAT      Comparativo mes a mes por categoria con variacion % (LAG + funcion PIPELINED)
 36 REP_HIST_ESTADO_METAS        Historial de cambios de estado de metas (lee AUD_I5_HIST_ESTADO_METAS, llenada por TRG_I5_HIST_ESTADO_METAS)
*/

/*===============================================
  LIMPIEZA
===============================================*/
BEGIN EXECUTE IMMEDIATE 'DROP PACKAGE FINANCISTA.PKG_REP_I5';      EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TYPE FINANCISTA.T_I5_COMP_TAB';      EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TYPE FINANCISTA.T_I5_COMP_ROW';      EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TYPE FINANCISTA.T_I5_FLUJO_TAB';     EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TYPE FINANCISTA.T_I5_FLUJO_ROW';     EXCEPTION WHEN OTHERS THEN NULL; END;
/

/*===============================================
  TIPOS DE COLECCION
===============================================*/
-- Reporte 29: fila del comparativo (funcion PIPELINED)
CREATE OR REPLACE TYPE FINANCISTA.T_I5_COMP_ROW AS OBJECT (
  categoria      VARCHAR2(50),
  mes            VARCHAR2(7),     -- 'YYYY-MM'
  total_gasto    NUMBER(12,2),
  mes_anterior   NUMBER(12,2),    -- gasto del mes previo (NULL si es el primer mes del rango)
  variacion      NUMBER(12,2),
  variacion_pct  NUMBER(10,2),
  tendencia      VARCHAR2(10)     -- BASE | NUEVO | SUBE | BAJA | IGUAL
);
/
CREATE OR REPLACE TYPE FINANCISTA.T_I5_COMP_TAB AS TABLE OF FINANCISTA.T_I5_COMP_ROW;
/

-- Reporte 26: fila del flujo proyectado (nested table)
CREATE OR REPLACE TYPE FINANCISTA.T_I5_FLUJO_ROW AS OBJECT (
  mes                VARCHAR2(7),   -- 'YYYY-MM'
  saldo_inicial      NUMBER(12,2),
  ingreso_proy       NUMBER(12,2),
  gasto_proy         NUMBER(12,2),
  aporte_metas_proy  NUMBER(12,2),
  flujo_neto         NUMBER(12,2),
  saldo_proy         NUMBER(12,2)
);
/
CREATE OR REPLACE TYPE FINANCISTA.T_I5_FLUJO_TAB AS TABLE OF FINANCISTA.T_I5_FLUJO_ROW;
/

/*===============================================
  ESPECIFICACION DEL PKG_REP_I5
===============================================*/
CREATE OR REPLACE PACKAGE FINANCISTA.PKG_REP_I5 AS

  -- Auxiliares usadas desde SQL (deben estar en la especificacion)
  FUNCTION fn_comparativo_cat(
    p_cod_cliente IN NUMBER,
    p_desde       IN DATE,
    p_hasta       IN DATE
  ) RETURN T_I5_COMP_TAB PIPELINED;

  -- Reporte 24: score de salud financiera (0-100) del cliente en el rango
  FUNCTION fn_score_salud(
    p_cod_cliente IN NUMBER,
    p_desde       IN DATE,
    p_hasta       IN DATE
  ) RETURN NUMBER;

  -- 1. Basico (Reporte 8)
  PROCEDURE REP_APORTES_POR_MES_T(
    p_cod_cliente IN  NUMBER,   -- ignorado (global, solo admin)
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_APORTES_POR_MES_X(
    p_cod_cliente IN  NUMBER,   -- ignorado (global, solo admin)
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 2. Especifico (Reporte 18)
  PROCEDURE REP_METAS_MULTICUENTA_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_METAS_MULTICUENTA_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_texto       OUT CLOB);

  -- 3. Especifico (Reporte 19)
  PROCEDURE REP_PATRIMONIO_CAT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_PATRIMONIO_CAT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_texto       OUT CLOB);

  -- 4. Complejo (Reporte 26)
  PROCEDURE REP_FLUJO_CAJA_PROY_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_FLUJO_CAJA_PROY_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,     -- ignorado
    p_hasta       IN  DATE,     -- ignorado
    p_texto       OUT CLOB);

  -- 5. Complejo (Reporte 29)
  PROCEDURE REP_COMPARATIVO_MES_CAT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_COMPARATIVO_MES_CAT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 6. Complejo (Reporte 24)
  PROCEDURE REP_SCORE_SALUD_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_SCORE_SALUD_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

  -- 7. Control (Reporte 36)
  PROCEDURE REP_HIST_ESTADO_METAS_T(
    p_cod_cliente IN  NUMBER,   -- ignorado (global, solo admin)
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR);

  PROCEDURE REP_HIST_ESTADO_METAS_X(
    p_cod_cliente IN  NUMBER,   -- ignorado (global, solo admin)
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB);

END PKG_REP_I5;
/

/*===============================================
  CUERPO DE PKG_REP_I5
===============================================*/
CREATE OR REPLACE PACKAGE BODY FINANCISTA.PKG_REP_I5 AS

  /*---------------------------------------------------------------
    Auxiliares privadas
  ---------------------------------------------------------------*/
  PROCEDURE validar_rango(p_desde IN DATE, p_hasta IN DATE) IS
  BEGIN
    IF p_desde IS NULL OR p_hasta IS NULL OR p_desde > p_hasta THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rango de fechas inválido');
    END IF;
  END validar_rango;

  /* Reporte 26: construye la coleccion con la proyeccion a 3 meses.
     Base: promedio mensual de los ultimos 6 meses completos (solo meses con actividad)
     de ingresos, gastos y aportes netos a metas; saldo inicial = suma de saldos actuales. */
  PROCEDURE proyectar_flujo(
    p_cod_cliente IN  NUMBER,
    p_flujo       OUT T_I5_FLUJO_TAB)
  IS
    v_fin        DATE := TRUNC(SYSDATE, 'MM');             -- limite superior (excluido)
    v_ini        DATE := ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -6);
    v_prom_ing   NUMBER := 0;
    v_prom_gas   NUMBER := 0;
    v_prom_apo   NUMBER := 0;
    v_saldo_ini  NUMBER := 0;
    v_neto       NUMBER;
    v_saldo_fin  NUMBER;
    v_mes        DATE;
  BEGIN
    p_flujo := T_I5_FLUJO_TAB();

    SELECT NVL(AVG(ing), 0), NVL(AVG(gas), 0)
      INTO v_prom_ing, v_prom_gas
      FROM (SELECT TRUNC(m.fecha, 'MM') AS mes,
                   SUM(CASE WHEN m.tipo = 'I' THEN m.monto ELSE 0 END) AS ing,
                   SUM(CASE WHEN m.tipo = 'G' THEN m.monto ELSE 0 END) AS gas
              FROM movimientos m
              JOIN cuentas c ON c.id_cuenta = m.id_cuenta
             WHERE c.cod_cliente = p_cod_cliente
               AND m.fecha >= v_ini AND m.fecha < v_fin
             GROUP BY TRUNC(m.fecha, 'MM'));

    SELECT NVL(AVG(neto), 0)
      INTO v_prom_apo
      FROM (SELECT TRUNC(a.fecha, 'MM') AS mes,
                   SUM(CASE WHEN a.tipo = 'A' THEN a.monto ELSE -a.monto END) AS neto
              FROM aportes_meta a
              JOIN cuentas c ON c.id_cuenta = a.id_cuenta
             WHERE c.cod_cliente = p_cod_cliente
               AND a.fecha >= v_ini AND a.fecha < v_fin
             GROUP BY TRUNC(a.fecha, 'MM'));

    SELECT NVL(SUM(saldo), 0)
      INTO v_saldo_ini
      FROM cuentas
     WHERE cod_cliente = p_cod_cliente;

    v_saldo_fin := v_saldo_ini;
    FOR i IN 1 .. 3 LOOP
      v_mes  := ADD_MONTHS(v_fin, i);
      v_neto := v_prom_ing - v_prom_gas - v_prom_apo;

      p_flujo.EXTEND;
      p_flujo(p_flujo.LAST) := T_I5_FLUJO_ROW(
        TO_CHAR(v_mes, 'YYYY-MM'),
        ROUND(v_saldo_fin, 2),
        ROUND(v_prom_ing, 2),
        ROUND(v_prom_gas, 2),
        ROUND(v_prom_apo, 2),
        ROUND(v_neto, 2),
        ROUND(v_saldo_fin + v_neto, 2));

      v_saldo_fin := v_saldo_fin + v_neto;
    END LOOP;
  END proyectar_flujo;

  /* Reporte 24: calcula el score (0-100) y sus componentes.
       Ahorro   (40 pts): tasa de ahorro = (ingresos-gastos)/ingresos; 20 % o mas = 40 pts, 0 % o menos = 0.
       Fijos    (30 pts): gastos de categoria FIJA / ingresos; hasta 50 % = 30 pts, 80 % o mas = 0, lineal entre ambos.
       Metas    (30 pts): metas no vencidas / metas no canceladas; sin metas = 15 pts (neutral).
     Sin ingresos en el rango: 0 pts en ahorro y fijos. */
  TYPE t_score IS RECORD (
    ingresos     NUMBER,
    gastos       NUMBER,
    fijos        NUMBER,
    tasa_ahorro  NUMBER,
    ratio_fijos  NUMBER,
    metas_tot    NUMBER,
    metas_sanas  NUMBER,
    pts_ahorro   NUMBER,
    pts_fijos    NUMBER,
    pts_metas    NUMBER,
    score        NUMBER,
    nivel        VARCHAR2(10));

  FUNCTION calcular_score(
    p_cod_cliente IN NUMBER,
    p_desde       IN DATE,
    p_hasta       IN DATE
  ) RETURN t_score
  IS
    r t_score;
  BEGIN
    SELECT NVL(SUM(CASE WHEN m.tipo = 'I' THEN m.monto END), 0),
           NVL(SUM(CASE WHEN m.tipo = 'G' THEN m.monto END), 0),
           NVL(SUM(CASE WHEN m.tipo = 'G' AND cg.tipo = 'FIJA' THEN m.monto END), 0)
      INTO r.ingresos, r.gastos, r.fijos
      FROM movimientos m
      JOIN cuentas c                 ON c.id_cuenta     = m.id_cuenta
      LEFT JOIN gastos g             ON g.id_movimiento = m.id_movimiento
      LEFT JOIN categoria_gastos cg  ON cg.id_categoria = g.id_categoria
     WHERE c.cod_cliente = p_cod_cliente
       AND m.fecha BETWEEN p_desde AND p_hasta;

    SELECT COUNT(*),
           NVL(SUM(CASE WHEN e.estado <> 'VENCIDA' THEN 1 ELSE 0 END), 0)
      INTO r.metas_tot, r.metas_sanas
      FROM metas mt
      JOIN estado_metas e ON e.id_estado = mt.id_estado
     WHERE mt.cod_cliente = p_cod_cliente
       AND e.estado <> 'CANCELADA';

    IF r.ingresos > 0 THEN
      r.tasa_ahorro := ROUND((r.ingresos - r.gastos) / r.ingresos * 100, 2);
      r.ratio_fijos := ROUND(r.fijos / r.ingresos * 100, 2);
      r.pts_ahorro  := 40 * LEAST(GREATEST(r.tasa_ahorro, 0), 20) / 20;
      r.pts_fijos   := 30 * (1 - LEAST(GREATEST(r.ratio_fijos - 50, 0), 30) / 30);
    ELSE
      r.tasa_ahorro := NULL;
      r.ratio_fijos := NULL;
      r.pts_ahorro  := 0;
      r.pts_fijos   := 0;
    END IF;

    r.pts_metas := CASE WHEN r.metas_tot = 0 THEN 15
                        ELSE 30 * r.metas_sanas / r.metas_tot END;

    r.pts_ahorro := ROUND(r.pts_ahorro, 1);
    r.pts_fijos  := ROUND(r.pts_fijos, 1);
    r.pts_metas  := ROUND(r.pts_metas, 1);
    r.score      := ROUND(r.pts_ahorro + r.pts_fijos + r.pts_metas, 1);
    r.nivel      := CASE WHEN r.score >= 80 THEN 'EXCELENTE'
                         WHEN r.score >= 60 THEN 'BUENA'
                         WHEN r.score >= 40 THEN 'REGULAR'
                         ELSE 'CRITICA' END;
    RETURN r;
  END calcular_score;

  /*---------------------------------------------------------------
    Funciones publicas auxiliares
  ---------------------------------------------------------------*/
  -- Reporte 29: funcion PIPELINED con LAG
  FUNCTION fn_comparativo_cat(
    p_cod_cliente IN NUMBER,
    p_desde       IN DATE,
    p_hasta       IN DATE
  ) RETURN T_I5_COMP_TAB PIPELINED
  IS
    v_prev NUMBER;
    v_var  NUMBER;
    v_pct  NUMBER;
    v_tend VARCHAR2(10);
  BEGIN
    FOR r IN (
      SELECT t.categoria,
             t.mes,
             t.total,
             LAG(t.mes)   OVER (PARTITION BY t.categoria ORDER BY t.mes) AS mes_ant,
             LAG(t.total) OVER (PARTITION BY t.categoria ORDER BY t.mes) AS total_ant
        FROM (SELECT cg.categoria                AS categoria,
                     TRUNC(m.fecha, 'MM')        AS mes,
                     SUM(m.monto)                AS total
                FROM movimientos m
                JOIN cuentas c           ON c.id_cuenta     = m.id_cuenta
                JOIN gastos g            ON g.id_movimiento = m.id_movimiento
                JOIN categoria_gastos cg ON cg.id_categoria = g.id_categoria
               WHERE c.cod_cliente = p_cod_cliente
                 AND m.tipo = 'G'
                 AND m.fecha BETWEEN p_desde AND p_hasta
               GROUP BY cg.categoria, TRUNC(m.fecha, 'MM')) t
       ORDER BY t.categoria, t.mes
    ) LOOP
      IF r.mes_ant IS NULL THEN
        v_prev := NULL;                       -- primer mes de la categoria en el rango
      ELSIF r.mes_ant = ADD_MONTHS(r.mes, -1) THEN
        v_prev := r.total_ant;                -- mes inmediato anterior
      ELSE
        v_prev := 0;                          -- hubo meses sin gasto en medio
      END IF;

      IF v_prev IS NULL THEN
        v_var := NULL; v_pct := NULL; v_tend := 'BASE';
      ELSIF v_prev = 0 THEN
        v_var := r.total; v_pct := NULL; v_tend := 'NUEVO';
      ELSE
        v_var  := r.total - v_prev;
        v_pct  := ROUND((r.total - v_prev) / v_prev * 100, 2);
        v_tend := CASE WHEN v_var > 0 THEN 'SUBE' WHEN v_var < 0 THEN 'BAJA' ELSE 'IGUAL' END;
      END IF;

      PIPE ROW (T_I5_COMP_ROW(r.categoria, TO_CHAR(r.mes, 'YYYY-MM'),
                              r.total, v_prev, v_var, v_pct, v_tend));
    END LOOP;
    RETURN;
  END fn_comparativo_cat;

  -- Reporte 24: score de salud financiera
  FUNCTION fn_score_salud(
    p_cod_cliente IN NUMBER,
    p_desde       IN DATE,
    p_hasta       IN DATE
  ) RETURN NUMBER
  IS
    r t_score;
  BEGIN
    r := calcular_score(p_cod_cliente, p_desde, p_hasta);
    RETURN r.score;
  END fn_score_salud;

  /*---------------------------------------------------------------
    1. BASICO (Reporte 8): Aportes por mes
  ---------------------------------------------------------------*/
  PROCEDURE REP_APORTES_POR_MES_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    validar_rango(p_desde, p_hasta);

    OPEN p_cursor FOR
      SELECT TO_CHAR(fecha, 'YYYY-MM')                                      AS mes,
             COUNT(CASE WHEN tipo = 'A' THEN 1 END)                         AS cant_aportes,
             COUNT(CASE WHEN tipo = 'R' THEN 1 END)                         AS cant_retiros,
             NVL(SUM(CASE WHEN tipo = 'A' THEN monto END), 0)               AS total_aportado,
             NVL(SUM(CASE WHEN tipo = 'R' THEN monto END), 0)               AS total_retirado,
             NVL(SUM(CASE WHEN tipo = 'A' THEN monto ELSE -monto END), 0)   AS neto,
             NVL(ROUND(AVG(CASE WHEN tipo = 'A' THEN monto END), 2), 0)     AS promedio_aporte,
             COUNT(DISTINCT id_meta)                                        AS metas_con_movimiento,
             NVL(ROUND(RATIO_TO_REPORT(SUM(CASE WHEN tipo = 'A' THEN monto ELSE 0 END))
                       OVER () * 100, 2), 0)                                AS pct_del_periodo
        FROM aportes_meta
       WHERE fecha BETWEEN p_desde AND p_hasta
       GROUP BY TO_CHAR(fecha, 'YYYY-MM')
       ORDER BY mes;
  END REP_APORTES_POR_MES_T;

  PROCEDURE REP_APORTES_POR_MES_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_apo IS
      SELECT TO_CHAR(fecha, 'YYYY-MM')                                      AS mes,
             COUNT(CASE WHEN tipo = 'A' THEN 1 END)                         AS cant_aportes,
             COUNT(CASE WHEN tipo = 'R' THEN 1 END)                         AS cant_retiros,
             NVL(SUM(CASE WHEN tipo = 'A' THEN monto END), 0)               AS total_aportado,
             NVL(SUM(CASE WHEN tipo = 'R' THEN monto END), 0)               AS total_retirado,
             NVL(SUM(CASE WHEN tipo = 'A' THEN monto ELSE -monto END), 0)   AS neto,
             NVL(ROUND(AVG(CASE WHEN tipo = 'A' THEN monto END), 2), 0)     AS promedio_aporte,
             COUNT(DISTINCT id_meta)                                        AS metas_con_movimiento
        FROM aportes_meta
       WHERE fecha BETWEEN p_desde AND p_hasta
       GROUP BY TO_CHAR(fecha, 'YYYY-MM')
       ORDER BY mes;

    v_hay     BOOLEAN := FALSE;
    v_tot_apo NUMBER  := 0;
    v_tot_ret NUMBER  := 0;
  BEGIN
    validar_rango(p_desde, p_hasta);

    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Aportes a metas por mes', '')
            || pkg_rep_util.linea('Desde', TO_CHAR(p_desde, 'DD/MM/YYYY'))
            || pkg_rep_util.linea('Hasta', TO_CHAR(p_hasta, 'DD/MM/YYYY'))
            || pkg_rep_util.separador;

    FOR r IN c_apo LOOP
      v_hay     := TRUE;
      v_tot_apo := v_tot_apo + r.total_aportado;
      v_tot_ret := v_tot_ret + r.total_retirado;
      p_texto := p_texto
              || pkg_rep_util.linea('Mes', r.mes)
              || pkg_rep_util.linea('  Aportes (cantidad)', TO_CHAR(r.cant_aportes))
              || pkg_rep_util.linea('  Total aportado', pkg_rep_util.monto(r.total_aportado))
              || pkg_rep_util.linea('  Retiros (cantidad)', TO_CHAR(r.cant_retiros))
              || pkg_rep_util.linea('  Total retirado', pkg_rep_util.monto(r.total_retirado))
              || pkg_rep_util.linea('  Neto del mes', pkg_rep_util.monto(r.neto))
              || pkg_rep_util.linea('  Aporte promedio', pkg_rep_util.monto(r.promedio_aporte))
              || pkg_rep_util.linea('  Metas con movimiento', TO_CHAR(r.metas_con_movimiento))
              || pkg_rep_util.separador;
    END LOOP;

    IF v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('TOTAL APORTADO', pkg_rep_util.monto(v_tot_apo))
              || pkg_rep_util.linea('TOTAL RETIRADO', pkg_rep_util.monto(v_tot_ret))
              || pkg_rep_util.linea('NETO DEL PERIODO', pkg_rep_util.monto(v_tot_apo - v_tot_ret))
              || pkg_rep_util.separador;
    ELSE
      p_texto := p_texto
              || pkg_rep_util.linea('Sin aportes en el rango indicado.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(NULL);
  END REP_APORTES_POR_MES_X;

  /*---------------------------------------------------------------
    2. ESPECIFICO (Reporte 18): Metas con aportes desde mas de una cuenta
  ---------------------------------------------------------------*/
  PROCEDURE REP_METAS_MULTICUENTA_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT m.id_meta,
             m.nombre_meta,
             e.estado                                                    AS estado,
             COUNT(DISTINCT a.id_cuenta)                                 AS cuentas_distintas,
             COUNT(*)                                                    AS cant_aportes,
             SUM(a.monto)                                                AS total_aportado,
             m.monto_objetivo,
             ROUND(NVL(m.saldo, 0) / NULLIF(m.monto_objetivo, 0) * 100, 2) AS avance_pct,
             LISTAGG(DISTINCT c.nombre_cuenta, ', ')
               WITHIN GROUP (ORDER BY c.nombre_cuenta)                   AS cuentas_origen
        FROM metas m
        JOIN estado_metas e   ON e.id_estado = m.id_estado
        JOIN aportes_meta a   ON a.id_meta   = m.id_meta AND a.tipo = 'A'
        JOIN cuentas c        ON c.id_cuenta = a.id_cuenta
       WHERE m.cod_cliente = p_cod_cliente
       GROUP BY m.id_meta, m.nombre_meta, e.estado, m.monto_objetivo, m.saldo
      HAVING COUNT(DISTINCT a.id_cuenta) > 1
       ORDER BY cuentas_distintas DESC, total_aportado DESC;
  END REP_METAS_MULTICUENTA_T;

  PROCEDURE REP_METAS_MULTICUENTA_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_mc IS
      SELECT m.nombre_meta,
             e.estado                                                    AS estado,
             COUNT(DISTINCT a.id_cuenta)                                 AS cuentas_distintas,
             COUNT(*)                                                    AS cant_aportes,
             SUM(a.monto)                                                AS total_aportado,
             m.monto_objetivo,
             ROUND(NVL(m.saldo, 0) / NULLIF(m.monto_objetivo, 0) * 100, 2) AS avance_pct,
             LISTAGG(DISTINCT c.nombre_cuenta, ', ')
               WITHIN GROUP (ORDER BY c.nombre_cuenta)                   AS cuentas_origen
        FROM metas m
        JOIN estado_metas e   ON e.id_estado = m.id_estado
        JOIN aportes_meta a   ON a.id_meta   = m.id_meta AND a.tipo = 'A'
        JOIN cuentas c        ON c.id_cuenta = a.id_cuenta
       WHERE m.cod_cliente = p_cod_cliente
       GROUP BY m.id_meta, m.nombre_meta, e.estado, m.monto_objetivo, m.saldo
      HAVING COUNT(DISTINCT a.id_cuenta) > 1
       ORDER BY cuentas_distintas DESC, total_aportado DESC;

    v_hay BOOLEAN := FALSE;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Metas con aportes desde más de una cuenta', '')
            || pkg_rep_util.separador;

    FOR r IN c_mc LOOP
      v_hay := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Meta', r.nombre_meta)
              || pkg_rep_util.linea('  Estado', r.estado)
              || pkg_rep_util.linea('  Cuentas distintas', TO_CHAR(r.cuentas_distintas))
              || pkg_rep_util.linea('  Cuentas de origen', r.cuentas_origen)
              || pkg_rep_util.linea('  Aportes (cantidad)', TO_CHAR(r.cant_aportes))
              || pkg_rep_util.linea('  Total aportado', pkg_rep_util.monto(r.total_aportado))
              || pkg_rep_util.linea('  Monto objetivo', pkg_rep_util.monto(r.monto_objetivo))
              || pkg_rep_util.linea('  Avance', TO_CHAR(r.avance_pct) || ' %')
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('Ninguna meta recibe aportes de más de una cuenta.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_METAS_MULTICUENTA_X;

  /*---------------------------------------------------------------
    3. ESPECIFICO (Reporte 19): Patrimonio por categoria de cuenta
  ---------------------------------------------------------------*/
  PROCEDURE REP_PATRIMONIO_CAT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    OPEN p_cursor FOR
      SELECT cc.categoria                                           AS categoria,
             COUNT(c.id_cuenta)                                     AS cant_cuentas,
             NVL(SUM(c.saldo), 0)                                   AS saldo_total,
             NVL(ROUND(AVG(c.saldo), 2), 0)                         AS saldo_promedio,
             NVL(MAX(c.saldo), 0)                                   AS saldo_maximo,
             NVL(ROUND(RATIO_TO_REPORT(SUM(c.saldo)) OVER () * 100, 2), 0) AS pct_patrimonio
        FROM categoria_cuentas cc
        LEFT JOIN cuentas c
               ON c.id_categoria = cc.id_categoria
              AND c.cod_cliente  = p_cod_cliente
       GROUP BY cc.id_categoria, cc.categoria
       ORDER BY saldo_total DESC, cc.categoria;
  END REP_PATRIMONIO_CAT_T;

  PROCEDURE REP_PATRIMONIO_CAT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_pat IS
      SELECT cc.categoria                                           AS categoria,
             COUNT(c.id_cuenta)                                     AS cant_cuentas,
             NVL(SUM(c.saldo), 0)                                   AS saldo_total,
             NVL(ROUND(AVG(c.saldo), 2), 0)                         AS saldo_promedio,
             NVL(MAX(c.saldo), 0)                                   AS saldo_maximo,
             NVL(ROUND(RATIO_TO_REPORT(SUM(c.saldo)) OVER () * 100, 2), 0) AS pct_patrimonio
        FROM categoria_cuentas cc
        LEFT JOIN cuentas c
               ON c.id_categoria = cc.id_categoria
              AND c.cod_cliente  = p_cod_cliente
       GROUP BY cc.id_categoria, cc.categoria
       ORDER BY saldo_total DESC, cc.categoria;

    v_total   NUMBER := 0;
    v_cuentas NUMBER := 0;
  BEGIN
    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Patrimonio por categoría de cuenta', '')
            || pkg_rep_util.separador;

    FOR r IN c_pat LOOP
      v_total   := v_total + r.saldo_total;
      v_cuentas := v_cuentas + r.cant_cuentas;
      p_texto := p_texto
              || pkg_rep_util.linea('Categoría', r.categoria)
              || pkg_rep_util.linea('  Cuentas', TO_CHAR(r.cant_cuentas))
              || pkg_rep_util.linea('  Saldo total', pkg_rep_util.monto(r.saldo_total))
              || pkg_rep_util.linea('  Saldo promedio', pkg_rep_util.monto(r.saldo_promedio))
              || pkg_rep_util.linea('  Saldo máximo', pkg_rep_util.monto(r.saldo_maximo))
              || pkg_rep_util.linea('  % del patrimonio', TO_CHAR(r.pct_patrimonio) || ' %')
              || pkg_rep_util.separador;
    END LOOP;

    p_texto := p_texto
            || pkg_rep_util.linea('Total de cuentas', TO_CHAR(v_cuentas))
            || pkg_rep_util.linea('PATRIMONIO TOTAL', pkg_rep_util.monto(v_total))
            || pkg_rep_util.separador
            || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_PATRIMONIO_CAT_X;

  /*---------------------------------------------------------------
    4. COMPLEJO (Reporte 26): Flujo de caja proyectado a 3 meses
  ---------------------------------------------------------------*/
  PROCEDURE REP_FLUJO_CAJA_PROY_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
    v_flujo T_I5_FLUJO_TAB;
  BEGIN
    proyectar_flujo(p_cod_cliente, v_flujo);

    OPEN p_cursor FOR
      SELECT f.mes,
             f.saldo_inicial,
             f.ingreso_proy,
             f.gasto_proy,
             f.aporte_metas_proy,
             f.flujo_neto,
             f.saldo_proy
        FROM TABLE(CAST(v_flujo AS T_I5_FLUJO_TAB)) f
       ORDER BY f.mes;
  END REP_FLUJO_CAJA_PROY_T;

  PROCEDURE REP_FLUJO_CAJA_PROY_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    v_flujo T_I5_FLUJO_TAB;
  BEGIN
    proyectar_flujo(p_cod_cliente, v_flujo);

    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Flujo de caja proyectado (3 meses)', '')
            || pkg_rep_util.linea('Base de cálculo', 'Promedio mensual de los últimos 6 meses')
            || pkg_rep_util.linea('Saldo actual de cuentas', pkg_rep_util.monto(v_flujo(v_flujo.FIRST).saldo_inicial))
            || pkg_rep_util.separador;

    FOR i IN v_flujo.FIRST .. v_flujo.LAST LOOP
      p_texto := p_texto
              || pkg_rep_util.linea('Mes', v_flujo(i).mes)
              || pkg_rep_util.linea('  Saldo inicial', pkg_rep_util.monto(v_flujo(i).saldo_inicial))
              || pkg_rep_util.linea('  Ingresos proyectados', pkg_rep_util.monto(v_flujo(i).ingreso_proy))
              || pkg_rep_util.linea('  Gastos proyectados', pkg_rep_util.monto(v_flujo(i).gasto_proy))
              || pkg_rep_util.linea('  Aportes netos a metas', pkg_rep_util.monto(v_flujo(i).aporte_metas_proy))
              || pkg_rep_util.linea('  Flujo neto', pkg_rep_util.monto(v_flujo(i).flujo_neto))
              || pkg_rep_util.linea('  Saldo proyectado', pkg_rep_util.monto(v_flujo(i).saldo_proy))
              || pkg_rep_util.separador;
    END LOOP;

    p_texto := p_texto
            || pkg_rep_util.linea('Nota', 'Proyección estimada; no es un valor garantizado.')
            || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_FLUJO_CAJA_PROY_X;

  /*---------------------------------------------------------------
    5. COMPLEJO (Reporte 29): Comparativo mes a mes por categoria (LAG + PIPELINED)
  ---------------------------------------------------------------*/
  PROCEDURE REP_COMPARATIVO_MES_CAT_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    validar_rango(p_desde, p_hasta);

    OPEN p_cursor FOR
      SELECT x.categoria,
             x.mes,
             x.total_gasto,
             x.mes_anterior,
             x.variacion,
             x.variacion_pct,
             x.tendencia
        FROM TABLE(PKG_REP_I5.fn_comparativo_cat(p_cod_cliente, p_desde, p_hasta)) x
       ORDER BY x.categoria, x.mes;
  END REP_COMPARATIVO_MES_CAT_T;

  PROCEDURE REP_COMPARATIVO_MES_CAT_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_cmp IS
      SELECT x.categoria, x.mes, x.total_gasto, x.mes_anterior,
             x.variacion, x.variacion_pct, x.tendencia
        FROM TABLE(PKG_REP_I5.fn_comparativo_cat(p_cod_cliente, p_desde, p_hasta)) x
       ORDER BY x.categoria, x.mes;

    v_hay      BOOLEAN := FALSE;
    v_cat_prev VARCHAR2(50) := '#';
  BEGIN
    validar_rango(p_desde, p_hasta);

    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Comparativo mensual de gastos por categoría', '')
            || pkg_rep_util.linea('Desde', TO_CHAR(p_desde, 'DD/MM/YYYY'))
            || pkg_rep_util.linea('Hasta', TO_CHAR(p_hasta, 'DD/MM/YYYY'))
            || pkg_rep_util.separador;

    FOR r IN c_cmp LOOP
      v_hay := TRUE;
      IF r.categoria <> v_cat_prev THEN
        p_texto := p_texto || pkg_rep_util.linea('CATEGORÍA: ' || r.categoria, '');
        v_cat_prev := r.categoria;
      END IF;

      p_texto := p_texto
              || pkg_rep_util.linea('  ' || r.mes,
                    pkg_rep_util.monto(r.total_gasto)
                    || '  [' || r.tendencia || ']'
                    || CASE WHEN r.variacion_pct IS NOT NULL
                            THEN '  ' || TO_CHAR(r.variacion_pct) || ' %'
                       END);
    END LOOP;

    IF v_hay THEN
      p_texto := p_texto || pkg_rep_util.separador;
    ELSE
      p_texto := p_texto
              || pkg_rep_util.linea('Sin gastos en el rango indicado.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_COMPARATIVO_MES_CAT_X;

  /*---------------------------------------------------------------
    6. COMPLEJO (Reporte 24): Score de salud financiera
  ---------------------------------------------------------------*/
  PROCEDURE REP_SCORE_SALUD_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
    r t_score;
  BEGIN
    validar_rango(p_desde, p_hasta);
    r := calcular_score(p_cod_cliente, p_desde, p_hasta);

    OPEN p_cursor FOR
      SELECT 1 AS orden, 'Tasa de ahorro' AS criterio,
             CASE WHEN r.tasa_ahorro IS NULL THEN 'Sin ingresos'
                  ELSE TO_CHAR(r.tasa_ahorro) || ' %' END AS indicador,
             r.pts_ahorro AS puntos, 40 AS maximo, NULL AS nivel
        FROM dual
      UNION ALL
      SELECT 2, 'Gastos fijos sobre ingresos',
             CASE WHEN r.ratio_fijos IS NULL THEN 'Sin ingresos'
                  ELSE TO_CHAR(r.ratio_fijos) || ' %' END,
             r.pts_fijos, 30, NULL
        FROM dual
      UNION ALL
      SELECT 3, 'Metas al día',
             CASE WHEN r.metas_tot = 0 THEN 'Sin metas'
                  ELSE TO_CHAR(r.metas_sanas) || ' de ' || TO_CHAR(r.metas_tot) END,
             r.pts_metas, 30, NULL
        FROM dual
      UNION ALL
      SELECT 4, 'SCORE TOTAL', TO_CHAR(r.score) || ' / 100',
             r.score, 100, r.nivel
        FROM dual
      ORDER BY 1;
  END REP_SCORE_SALUD_T;

  PROCEDURE REP_SCORE_SALUD_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    r t_score;
  BEGIN
    validar_rango(p_desde, p_hasta);
    r := calcular_score(p_cod_cliente, p_desde, p_hasta);

    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Score de salud financiera', '')
            || pkg_rep_util.linea('Desde', TO_CHAR(p_desde, 'DD/MM/YYYY'))
            || pkg_rep_util.linea('Hasta', TO_CHAR(p_hasta, 'DD/MM/YYYY'))
            || pkg_rep_util.separador
            || pkg_rep_util.linea('Ingresos del periodo', pkg_rep_util.monto(r.ingresos))
            || pkg_rep_util.linea('Gastos del periodo', pkg_rep_util.monto(r.gastos))
            || pkg_rep_util.linea('  de los cuales fijos', pkg_rep_util.monto(r.fijos))
            || pkg_rep_util.separador
            || pkg_rep_util.linea('1. Tasa de ahorro',
                  CASE WHEN r.tasa_ahorro IS NULL THEN 'Sin ingresos'
                       ELSE TO_CHAR(r.tasa_ahorro) || ' %' END)
            || pkg_rep_util.linea('   Puntos', TO_CHAR(r.pts_ahorro) || ' / 40')
            || pkg_rep_util.linea('2. Gastos fijos / ingresos',
                  CASE WHEN r.ratio_fijos IS NULL THEN 'Sin ingresos'
                       ELSE TO_CHAR(r.ratio_fijos) || ' %' END)
            || pkg_rep_util.linea('   Puntos', TO_CHAR(r.pts_fijos) || ' / 30')
            || pkg_rep_util.linea('3. Metas al día',
                  CASE WHEN r.metas_tot = 0 THEN 'Sin metas'
                       ELSE TO_CHAR(r.metas_sanas) || ' de ' || TO_CHAR(r.metas_tot) END)
            || pkg_rep_util.linea('   Puntos', TO_CHAR(r.pts_metas) || ' / 30')
            || pkg_rep_util.separador
            || pkg_rep_util.linea('SCORE TOTAL', TO_CHAR(r.score) || ' / 100')
            || pkg_rep_util.linea('Nivel', r.nivel)
            || pkg_rep_util.separador
            || pkg_rep_util.pie_cliente(p_cod_cliente);
  END REP_SCORE_SALUD_X;

  /*---------------------------------------------------------------
    7. CONTROL (Reporte 36): Historial de cambios de estado de metas
  ---------------------------------------------------------------*/
  PROCEDURE REP_HIST_ESTADO_METAS_T(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_cursor      OUT SYS_REFCURSOR)
  IS
  BEGIN
    validar_rango(p_desde, p_hasta);

    OPEN p_cursor FOR
      SELECT h.id_historial,
             TO_CHAR(h.fecha_evento, 'DD/MM/YYYY HH24:MI:SS')  AS fecha_hora,
             h.usuario_bd,
             h.id_meta,
             NVL(h.nombre_meta, '-')                           AS nombre_meta,
             NVL(ea.estado, '(creación)')                      AS estado_anterior,
             NVL(en.estado, '-')                               AS estado_nuevo,
             NVL(h.saldo_meta, 0)                              AS saldo_meta
        FROM aud_i5_hist_estado_metas h
        LEFT JOIN estado_metas ea ON ea.id_estado = h.id_estado_ant
        LEFT JOIN estado_metas en ON en.id_estado = h.id_estado_nue
       WHERE h.fecha_evento BETWEEN p_desde AND p_hasta
       ORDER BY h.id_historial DESC
       FETCH FIRST 50 ROWS ONLY;
  END REP_HIST_ESTADO_METAS_T;

  PROCEDURE REP_HIST_ESTADO_METAS_X(
    p_cod_cliente IN  NUMBER,
    p_desde       IN  DATE,
    p_hasta       IN  DATE,
    p_texto       OUT CLOB)
  IS
    CURSOR c_his IS
      SELECT h.id_historial,
             TO_CHAR(h.fecha_evento, 'DD/MM/YYYY HH24:MI:SS')  AS fecha_hora,
             h.usuario_bd,
             h.id_meta,
             NVL(h.nombre_meta, '-')                           AS nombre_meta,
             NVL(ea.estado, '(creación)')                      AS estado_anterior,
             NVL(en.estado, '-')                               AS estado_nuevo,
             NVL(h.saldo_meta, 0)                              AS saldo_meta
        FROM aud_i5_hist_estado_metas h
        LEFT JOIN estado_metas ea ON ea.id_estado = h.id_estado_ant
        LEFT JOIN estado_metas en ON en.id_estado = h.id_estado_nue
       WHERE h.fecha_evento BETWEEN p_desde AND p_hasta
       ORDER BY h.id_historial DESC
       FETCH FIRST 50 ROWS ONLY;

    v_hay BOOLEAN := FALSE;
  BEGIN
    validar_rango(p_desde, p_hasta);

    p_texto := pkg_rep_util.separador
            || pkg_rep_util.linea('Historial de estados de metas (Trigger :OLD/:NEW)', '')
            || pkg_rep_util.linea('Desde', TO_CHAR(p_desde, 'DD/MM/YYYY'))
            || pkg_rep_util.linea('Hasta', TO_CHAR(p_hasta, 'DD/MM/YYYY'))
            || pkg_rep_util.separador;

    FOR r IN c_his LOOP
      v_hay := TRUE;
      p_texto := p_texto
              || pkg_rep_util.linea('Evento #' || TO_CHAR(r.id_historial), r.fecha_hora)
              || pkg_rep_util.linea('  Meta', TO_CHAR(r.id_meta) || ' - ' || r.nombre_meta)
              || pkg_rep_util.linea('  Estado antes -> después', r.estado_anterior || ' -> ' || r.estado_nuevo)
              || pkg_rep_util.linea('  Saldo de la meta', pkg_rep_util.monto(r.saldo_meta))
              || pkg_rep_util.linea('  Usuario BD', r.usuario_bd)
              || pkg_rep_util.separador;
    END LOOP;

    IF NOT v_hay THEN
      p_texto := p_texto
              || pkg_rep_util.linea('No hay cambios de estado registrados en el rango.', '')
              || pkg_rep_util.separador;
    END IF;

    p_texto := p_texto || pkg_rep_util.pie_cliente(NULL);
  END REP_HIST_ESTADO_METAS_X;

END PKG_REP_I5;
/

SHOW ERRORS PACKAGE BODY FINANCISTA.PKG_REP_I5

/*===============================================
  PERMISOS Y REGISTRO EN LA TABLA REPORTES
===============================================*/
BEGIN
  EXECUTE IMMEDIATE 'GRANT EXECUTE ON FINANCISTA.PKG_REP_I5 TO APP_REPORTES';
EXCEPTION
  WHEN OTHERS THEN NULL; -- Si APP_REPORTES aun no existe, no falla
END;
/

DELETE FROM reportes WHERE paquete = 'PKG_REP_I5';

-- 1. Basico (B) - Reporte 8 (global: aportes_meta no tiene cod_cliente -> solo admin)
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('B', 'Aportes a metas por mes', 'Cantidad y total de aportes y retiros de metas agrupados por mes, con neto y promedio.', 'PKG_REP_I5', 'REP_APORTES_POR_MES_T', 'S', 'N', 'S', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('B', 'Aportes a metas por mes', 'Cantidad y total de aportes y retiros de metas agrupados por mes, con neto y promedio.', 'PKG_REP_I5', 'REP_APORTES_POR_MES_X', 'S', 'S', 'S', 'X');

-- 2. Especifico (E) - Reporte 18
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Metas con aportes de varias cuentas', 'Metas que has financiado desde más de una cuenta, con el detalle de las cuentas de origen y el avance.', 'PKG_REP_I5', 'REP_METAS_MULTICUENTA_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Metas con aportes de varias cuentas', 'Metas que has financiado desde más de una cuenta, con el detalle de las cuentas de origen y el avance.', 'PKG_REP_I5', 'REP_METAS_MULTICUENTA_X', 'N', 'S', 'N', 'X');

-- 3. Especifico (E) - Reporte 19
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Patrimonio por categoría de cuenta', 'Saldo total, promedio y porcentaje de tu patrimonio en cada categoría de cuenta.', 'PKG_REP_I5', 'REP_PATRIMONIO_CAT_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('E', 'Patrimonio por categoría de cuenta', 'Saldo total, promedio y porcentaje de tu patrimonio en cada categoría de cuenta.', 'PKG_REP_I5', 'REP_PATRIMONIO_CAT_X', 'N', 'S', 'N', 'X');

-- 4. Complejo (C) - Reporte 26
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Flujo de caja proyectado a 3 meses', 'Proyección de ingresos, gastos, aportes a metas y saldo para los próximos 3 meses según tu promedio de los últimos 6.', 'PKG_REP_I5', 'REP_FLUJO_CAJA_PROY_T', 'N', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Flujo de caja proyectado a 3 meses', 'Proyección de ingresos, gastos, aportes a metas y saldo para los próximos 3 meses según tu promedio de los últimos 6.', 'PKG_REP_I5', 'REP_FLUJO_CAJA_PROY_X', 'N', 'S', 'N', 'X');

-- 5. Complejo (C) - Reporte 29
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Comparativo mensual por categoría', 'Gasto de cada categoría mes a mes con la variación porcentual respecto al mes anterior.', 'PKG_REP_I5', 'REP_COMPARATIVO_MES_CAT_T', 'S', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Comparativo mensual por categoría', 'Gasto de cada categoría mes a mes con la variación porcentual respecto al mes anterior.', 'PKG_REP_I5', 'REP_COMPARATIVO_MES_CAT_X', 'S', 'S', 'N', 'X');

-- 6. Complejo (C) - Reporte 24
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Score de salud financiera', 'Puntaje de 0 a 100 según tu tasa de ahorro, el peso de tus gastos fijos y el estado de tus metas.', 'PKG_REP_I5', 'REP_SCORE_SALUD_T', 'S', 'N', 'N', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('C', 'Score de salud financiera', 'Puntaje de 0 a 100 según tu tasa de ahorro, el peso de tus gastos fijos y el estado de tus metas.', 'PKG_REP_I5', 'REP_SCORE_SALUD_X', 'S', 'S', 'N', 'X');

-- 7. Control (K) - Reporte 36
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Historial de estados de metas', 'Bitácora de cambios de estado de las metas con el estado anterior y el nuevo, registrada por un trigger de fila.', 'PKG_REP_I5', 'REP_HIST_ESTADO_METAS_T', 'S', 'N', 'S', 'T');
INSERT INTO reportes (categoria, nombre, descripcion, paquete, procedimiento, usa_fechas, activo, solo_admin, formato)
VALUES ('K', 'Historial de estados de metas', 'Bitácora de cambios de estado de las metas con el estado anterior y el nuevo, registrada por un trigger de fila.', 'PKG_REP_I5', 'REP_HIST_ESTADO_METAS_X', 'S', 'S', 'S', 'X');

COMMIT;

-- Verificacion de compilacion y registro
SELECT object_name, object_type, status
  FROM all_objects
 WHERE owner = 'FINANCISTA'
   AND object_name IN ('PKG_REP_I5', 'T_I5_COMP_ROW', 'T_I5_COMP_TAB', 'T_I5_FLUJO_ROW', 'T_I5_FLUJO_TAB')
 ORDER BY object_type, object_name;

SELECT id_reporte, categoria, nombre, procedimiento, activo, solo_admin
  FROM reportes
 WHERE paquete = 'PKG_REP_I5'
 ORDER BY id_reporte;
