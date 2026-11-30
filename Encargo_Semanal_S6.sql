/* PRY2205 - Consulta de Bases de Datos - Semana 6, Forma B
   BANK OF BONK. Ejecutar como PRY2205_S6 luego del poblado oficial. */
SET VERIFY OFF;

/* CASO 1 - Reporte de tarjetas. Ingresar 3 para el ejemplo.
   INTERSECT selecciona tarjetas que cumplen ambas condiciones. */
SELECT INITCAP(TRIM(TRIM(c.pnombre) || ' ' || TRIM(c.appaterno) || ' ' || TRIM(c.apmaterno))) AS "Nombre Cliente",
       TO_CHAR(c.numrun,'FM00G000G000','NLS_NUMERIC_CHARACTERS='',.''') || '-' || UPPER(c.dvrun) AS "RUT Cliente",
       TO_CHAR(c.fecha_inscripcion,'MON-YYYY','NLS_DATE_LANGUAGE=SPANISH') AS "Fecha Inscripción",
       CASE WHEN c.cod_region IN (1,2,3,4,15) THEN 'Zona Norte'
            WHEN c.cod_region IN (5,6,7,8,13,16) THEN 'Zona Centro'
            WHEN c.cod_region IN (9,10,11,12,14) THEN 'Zona Sur'
            ELSE 'Sin Clasificar' END AS "Zona cliente",
       tc.nombre_tipo_cliente AS "Tipo cliente",
       COUNT(*) AS "Transacciones",
       t.nro_tarjeta AS "Número tarjeta",
       TO_CHAR(t.cupo_compra,'FM$999G999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo compra",
       TO_CHAR(t.cupo_disp_compra,'FM$999G999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS "Cupo disponible",
       NVL(ROUND(t.cupo_disp_compra / NULLIF(t.cupo_compra,0) * 100),0) AS "Disponibilidad %"
FROM cliente c
JOIN tipo_cliente tc ON tc.cod_tipo_cliente = c.cod_tipo_cliente
JOIN tarjeta_cliente t ON t.numrun = c.numrun
JOIN transaccion_tarjeta_cliente tr ON tr.nro_tarjeta = t.nro_tarjeta
WHERE EXTRACT(YEAR FROM tr.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE)-1
  AND t.nro_tarjeta IN (
      SELECT a.nro_tarjeta
      FROM transaccion_tarjeta_cliente a
      WHERE EXTRACT(YEAR FROM a.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE)-1
      GROUP BY a.nro_tarjeta
      HAVING COUNT(*) >= &MINIMO_TRANSACCIONES
      INTERSECT
      SELECT b.nro_tarjeta
      FROM transaccion_tarjeta_cliente b
      JOIN tipo_transaccion_tarjeta tt ON tt.cod_tptran_tarjeta = b.cod_tptran_tarjeta
      WHERE EXTRACT(YEAR FROM b.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE)-1
        AND tt.cod_tptran_tarjeta IN (102,103)
  )
GROUP BY c.numrun,c.dvrun,c.pnombre,c.appaterno,c.apmaterno,c.fecha_inscripcion,
         c.cod_region,tc.nombre_tipo_cliente,t.nro_tarjeta,t.cupo_compra,t.cupo_disp_compra
ORDER BY "Transacciones" DESC,"Zona cliente" ASC,"Nombre Cliente" ASC;

/* CASO 2 - Regenerar el resumen anual sin duplicar filas.
   DELETE afecta exclusivamente la tabla de resultados.
   LEFT JOIN conserva clientes con tarjeta y sin transacciones del periodo. */
DELETE FROM resumen_compra_avance_puntos;

INSERT INTO resumen_compra_avance_puntos
    (run_cliente,nombre_cliente,monto_compras_avances,categorizacion_cliente,puntos)
SELECT TO_CHAR(c.numrun,'FM00G000G000','NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun),
       INITCAP(TRIM(TRIM(c.pnombre) || ' ' || NVL2(TRIM(c.snombre),TRIM(c.snombre)||' ','') || TRIM(c.appaterno) || ' ' || TRIM(c.apmaterno))),
       TO_CHAR(NVL(SUM(tr.monto_total_transaccion),0),'FM$999G999G999G990','NLS_NUMERIC_CHARACTERS='',.'''),
       CASE WHEN NVL(SUM(tr.monto_total_transaccion),0) < 100000 THEN 'SIN CATEGORIA'
            WHEN SUM(tr.monto_total_transaccion) <= 1000000 THEN 'BRONCE'
            WHEN SUM(tr.monto_total_transaccion) <= 4000000 THEN 'PLATA'
            WHEN SUM(tr.monto_total_transaccion) <= 8000000 THEN 'SILVER'
            WHEN SUM(tr.monto_total_transaccion) <= 15000000 THEN 'GOLD'
            ELSE 'PLATINUM' END,
       0
FROM cliente c
JOIN tarjeta_cliente t ON t.numrun = c.numrun
LEFT JOIN transaccion_tarjeta_cliente tr ON tr.nro_tarjeta = t.nro_tarjeta
    AND EXTRACT(YEAR FROM tr.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE)-1
WHERE c.fecha_inscripcion >= ADD_MONTHS(TRUNC(SYSDATE,'YYYY'),-120)
  AND c.fecha_inscripcion < TRUNC(SYSDATE,'YYYY')
GROUP BY c.numrun,c.dvrun,c.pnombre,c.snombre,c.appaterno,c.apmaterno;

SELECT * FROM resumen_compra_avance_puntos ORDER BY nombre_cliente;

/* CASO 3 - Actualizar puntos proporcionalmente sobre todas las tarjetas.
   La subconsulta SET calcula el total por cliente; EXISTS verifica el cupo. */
UPDATE resumen_compra_avance_puntos r
SET puntos = (
    SELECT NVL(ROUND(SUM(tr.monto_total_transaccion) / 10000 * 250),0)
    FROM cliente c
    JOIN tarjeta_cliente t ON t.numrun = c.numrun
    JOIN transaccion_tarjeta_cliente tr ON tr.nro_tarjeta = t.nro_tarjeta
    WHERE TO_CHAR(c.numrun,'FM00G000G000','NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun) = r.run_cliente
      AND EXTRACT(YEAR FROM tr.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE)-1
    GROUP BY c.numrun
)
WHERE r.categorizacion_cliente <> 'SIN CATEGORIA'
  AND EXISTS (
      SELECT 1 FROM cliente c
      JOIN tarjeta_cliente t ON t.numrun = c.numrun
      WHERE TO_CHAR(c.numrun,'FM00G000G000','NLS_NUMERIC_CHARACTERS='',.''') || '-' || LOWER(c.dvrun) = r.run_cliente
        AND t.cupo_compra >= 1000000
  );

SELECT * FROM resumen_compra_avance_puntos ORDER BY nombre_cliente;
COMMIT;
