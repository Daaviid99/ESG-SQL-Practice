/*
El ERP de la planta de Lyon tiene un problema crónico: a veces el
equipo de compras introduce dos o tres veces la misma factura de 
electricidad con IDs diferentes, o introduce correcciones de consumo
en fechas_pisad  as. Si cargamos esto directo a Power BI, inflamos la
huella de carbono de la empresa de cara a la auditoría CSRD
*/

WITH facturas_ordenadas AS (SELECT
    facility_name AS sede,
    ROW_NUMBER() OVER (PARTITION BY facturas.facility_id, MONTH(facturas.start_date) ORDER BY facturas.consumption_value DESC) AS indice_limpieza,
    start_date, 
    end_date,
    resource_type,
    consumption_value, 
    unit, 
    country
  FROM fact_utility_bills AS facturas
  LEFT JOIN dim_facilities AS sedes ON facturas.facility_id = sedes.facility_id
  WHERE resource_type = 'Electricity')

SELECT * 
FROM facturas_ordenadas
