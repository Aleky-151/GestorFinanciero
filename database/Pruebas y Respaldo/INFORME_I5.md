# Integrante 5 · Reportes, pruebas de integración y respaldo

## 1. Mis reportes (7)

| N.º | Cat. | Reporte | Procedimiento | Admin | Concepto de BD |
|---|---|---|---|---|---|
| 8 | B | Aportes a metas por mes | `PKG_REP_I5.REP_APORTES_POR_MES_T / _X` | Sí | `TO_CHAR` + `SUM`/`COUNT` condicional, `RATIO_TO_REPORT` |
| 18 | E | Metas con aportes de varias cuentas | `REP_METAS_MULTICUENTA_T / _X` | No | JOIN de 4 tablas, `GROUP BY` + `HAVING COUNT(DISTINCT)`, `LISTAGG` |
| 19 | E | Patrimonio por categoría de cuenta | `REP_PATRIMONIO_CAT_T / _X` | No | `LEFT JOIN`, `SUM`, `RATIO_TO_REPORT` |
| 24 | C | Score de salud financiera | `REP_SCORE_SALUD_T / _X` | No | Función con múltiples criterios, registro PL/SQL (`RECORD`), `LEAST`/`GREATEST` |
| 26 | C | Flujo de caja proyectado a 3 meses | `REP_FLUJO_CAJA_PROY_T / _X` | No | Colecciones PL/SQL (nested table de objetos), `TABLE(CAST())` |
| 29 | C | Comparativo mensual por categoría | `REP_COMPARATIVO_MES_CAT_T / _X` | No | `LAG`, función `PIPELINED`, tipo objeto/colección |
| 36 | K | Historial de estados de metas | `REP_HIST_ESTADO_METAS_T / _X` + `TRG_I5_HIST_ESTADO_METAS` | Sí | Trigger de fila `:OLD`/`:NEW`, `UPDATE OF` |

Cada reporte tiene dos filas en `REPORTES` (`_T` con `activo='N'` y `_X` con `activo='S'`, como el resto del equipo).

### Documentación breve por reporte (para pegar en la hoja compartida)

- **8 · Aportes por mes** — Objetivo: ver cuánto se aporta y retira de metas cada mes. Tabla: `aportes_meta`. Es global (la tabla no tiene `cod_cliente`), por eso es solo admin. Usa el rango de fechas.
- **18 · Metas multicuenta** — Objetivo: detectar metas financiadas desde 2 o más cuentas. Tablas: `metas`, `estado_metas`, `aportes_meta`, `cuentas`. Filtra por `p_cod_cliente`. Solo cuenta aportes (`tipo='A'`).
- **19 · Patrimonio por categoría** — Objetivo: cómo se reparte el saldo entre Ahorro/Débito/Efectivo/Fondo de Emergencia. Tablas: `categoria_cuentas`, `cuentas`. Muestra también categorías en 0 (LEFT JOIN).
- **24 · Score de salud financiera** — Objetivo: puntaje de 0 a 100 del cliente en el rango de fechas. Tablas: `movimientos`, `cuentas`, `gastos`, `categoria_gastos`, `metas`, `estado_metas`. Tres criterios: tasa de ahorro (40 pts; 20 % o más = máximo), gastos fijos sobre ingresos (30 pts; hasta 50 % = máximo, 80 % o más = 0) y metas al día = no vencidas / no canceladas (30 pts; sin metas = 15). Niveles: ≥80 EXCELENTE, ≥60 BUENA, ≥40 REGULAR, resto CRITICA. `fn_score_salud` es pública; el cálculo vive en `calcular_score` (privada, devuelve un `RECORD`). Los umbrales son una decisión de diseño: se pueden justificar y ajustar.
- **26 · Flujo de caja** — Objetivo: proyectar 3 meses. Promedio mensual de los últimos 6 meses completos (solo meses con actividad) de ingresos, gastos y aportes netos a metas; parte del saldo actual. La proyección se arma en una colección `T_I5_FLUJO_TAB` y se expone con `TABLE()`.
- **29 · Comparativo mensual** — Objetivo: variación % del gasto por categoría. `fn_comparativo_cat` es `PIPELINED`; usa `LAG` y detecta meses sin gasto intermedios (tendencia `BASE`/`NUEVO`/`SUBE`/`BAJA`/`IGUAL`).
- **36 · Historial de estados** — Objetivo: bitácora de cambios de `metas.id_estado`. El trigger solo observa (escribe en `aud_i5_hist_estado_metas`, ignora errores, ignora UPDATE sin cambio real de estado). Registra también lo que hace `sp_vencer_metas`.

## 2. Orden de ejecución de mis scripts

1. `11.Control_i5.sql` — tabla `AUD_I5_HIST_ESTADO_METAS`, trigger y prueba automática.
2. `Paquetes de Reportes/PKG_REP_I5.sql` — tipos, paquete, GRANT a `APP_REPORTES` y filas de `REPORTES`.
3. `Pruebas_y_Respaldo_I5/PRUEBA_reportes_I5.sql` — prueba de integración.

Requisitos: Oracle 19c o superior (`LISTAGG(DISTINCT …)`), 12c+ para `FETCH FIRST`. El reporte 24 usa `categoria_gastos.tipo` (columna que agrega el script 05).

## 3. Pruebas de integración (rol transversal)

- **Corrida en limpio:** `Pruebas_y_Respaldo_I5/00_EJECUTAR_TODO.sql` (orden de todos los scripts de `database/`).
- **Prueba de reportes:** `PRUEBA_reportes_I5.sql` ejecuta los 14 procedimientos con un cliente con datos y con uno sin datos, comprueba que no se modifican `cuentas`/`movimientos`/`metas`/`aportes_meta` (solo lectura) y valida dos reportes contra SQL independiente. Para probar los paquetes de otros integrantes basta cambiar el nombre del paquete y la lista.
- **Checklist PDF** (a marcar en la aplicación, por cada reporte registrado en `REPORTES`):
  - [ ] Aparece en el menú de su categoría (B/E/C/K) y el de control solo para ADMIN.
  - [ ] El PDF se ve incrustado en el `<iframe>` sin cortes ni caracteres raros (tildes, ñ, S/).
  - [ ] El botón de descarga entrega el PDF (`?descargar=true`).
  - [ ] Con un cliente sin datos muestra el mensaje de "sin datos" y no un error.
  - [ ] El reporte respeta el rango de fechas cuando `usa_fechas='S'`.
  - [ ] Cliente A no ve datos del cliente B.
  - [ ] Si falla: avisar al dueño del reporte, no corregirlo.

### Hallazgos de la lectura de los scripts existentes (para avisar a sus dueños)

> Revisión estática del repositorio; no se pudo ejecutar contra Oracle desde este entorno. Confirmar con la corrida real.

1. **`07. bd_Modulo de Reportes.sql`**: usa `id_opcion_ref = 21` y `WHERE id_opcion = 29` fijos. En una base limpia `OPCIONES` tiene 4 filas (ids 1–4), así que "Reportes" recibe el id 5 y los INSERT con referencia 21 fallan por FK. Debe tomar el id con `RETURNING`/subconsulta. Dueño: Integrante 1.
2. **`05.InsercionCategoriasMovimientos.sql`**: hace `UPDATE … WHERE categoria = 'Gastos de vivienda'`, pero `02` inserta `'Fijo'`, `'Variable'`…; ese UPDATE no afecta filas. Además el `CHECK` de `tipo` queda con categorías sin tipo. Dueño: quien lo creó.
3. **`04.InsercionDatosEjemplo.sql`** requiere que el usuario `demo` exista (se crea desde la app) y usa líneas `//` que SQL*Plus no acepta (SQL Developer sí).
4. **`01.user_financista.sql`** y **`06.[ADMIN]PermisoRequerido.sql`** deben correrse como sysdba; el runner lo indica.
5. **Impacto en el reporte 24:** como el UPDATE del script 05 no encuentra `'Gastos de vivienda'` y `'Fijo'` queda sin tipo, esos gastos no cuentan como fijos en el score hasta que se corrija.

## 4. Respaldo con Data Pump

Archivos en `Pruebas_y_Respaldo_I5/`:

| Archivo | Para qué |
|---|---|
| `01_preparar_respaldo.sql` | Crea `DIR_RESPALDO` y da permisos a `FINANCISTA` (como sysdba) |
| `expdp_financista.par` | Export del esquema, consistente (`FLASHBACK_TIME`) |
| `respaldo_diario.bat` | Respaldo diario con fecha en el nombre, retención de 7 días y log de errores |
| `impdp_restauracion_prueba.par` | Restaura en `FINANCISTA_REST` (no toca la base real) |
| `02_verificar_restauracion.sql` | Compara conteos por tabla y estado de objetos |

**Plan**
1. Una vez: crear `C:\proyectoFinanzas\respaldo`, ejecutar `01_preparar_respaldo.sql`.
2. Respaldo manual: `expdp financista/financista@localhost:1521/XEPDB1 PARFILE=expdp_financista.par`.
3. Respaldo programado: `schtasks /create /tn "Respaldo_Financista" /tr "C:\proyectoFinanzas\respaldo\respaldo_diario.bat" /sc daily /st 02:00`.
4. Restauración de prueba: `impdp system/<clave>@localhost:1521/XEPDB1 PARFILE=impdp_restauracion_prueba.par`.
5. Ejecutar `02_verificar_restauracion.sql`: todas las tablas deben salir `OK` y los objetos `VALID`.
6. Adjuntar al informe: capturas del `.log` del expdp/impdp y del resultado de verificación.

Nota: `COMPRESSION` no se usa porque requiere Advanced Compression (no disponible en XE).

## 5. Estructura para mi sección del informe
Objetivo · objetos usados (tablas, tipos, paquete, trigger) · código relevante (trigger, `fn_comparativo_cat`, `proyectar_flujo`) · capturas (7 PDFs, corrida de la prueba, expdp/impdp, verificación) · conceptos del curso (trigger de fila, colecciones, `PIPELINED`, analíticas, Data Pump).
