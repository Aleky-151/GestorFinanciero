SET ECHO ON
WHENEVER SQLERROR CONTINUE

PROMPT === 01 usuario y tablespace (sysdba) ===
@01.user_financista.sql
PROMPT === 06.[ADMIN] permiso CREATE JOB (sysdba) ===
@"06.[ADMIN]PermisoRequerido.sql"

CONNECT financista/financista@localhost:1521/XEPDB1
PROMPT === 02 a 05: esquema base y datos ===
@02.bd_financista.sql
@"03.bd_Modulo de Metas Financieras.sql"
PAUSE Crear usuario demo en la app y presionar ENTER
@04.InsercionDatosEjemplo.sql
@05.InsercionCategoriasMovimientos.sql

PROMPT === 06 job de vencimiento / 07 modulo de reportes / 08 utilitario ===
@06.VencimientoDeFechas.sql
@"07. bd_Modulo de Reportes.sql"
@08.PaqueteAuxiliar-Reportes.sql

PROMPT === 09 a 11 control, indices e I5 ===
@09.Control_i4.sql
@10.Indices_i4.sql
@11.Control_i5.sql

PROMPT === Paquetes de reportes ===
@"Paquetes de Reportes/PKG_REP_I1.sql"
@"Paquetes de Reportes/PKG_REP_I4.sql"
@"Paquetes de Reportes/PKG_REP_I5.sql"

PROMPT === Prueba de integracion I5 ===
@Pruebas_y_Respaldo_I5/PRUEBA_reportes_I5.sql

PROMPT === Objetos INVALID en el esquema (deben ser 0) ===
SELECT object_name, object_type FROM user_objects WHERE status = 'INVALID';
