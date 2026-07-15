-- =====================================================================
-- CONFIGURACIÓN INICIAL E INFRAESTRUCTURA DE DATOS ESG
-- Base de datos basada en estándares GHG Protocol, EPA y CSRD
-- =====================================================================

-- 1. Crear las tablas de Dimensiones (Maestros / MDM)

-- Centros operativos de la empresa (Ubicaciones, países, áreas corporativas)
c

-- Proveedores (Mapeados para Scope 3 - Categoría 1: Purchased Goods & Services)
CREATE OR REPLACE TABLE dim_suppliers AS
SELECT 
    supplier_id::VARCHAR AS supplier_id,
    supplier_name::VARCHAR AS supplier_name,
    esg_risk_rating::VARCHAR AS esg_risk_rating, -- 'High', 'Medium', 'Low'
    country::VARCHAR AS country
FROM (VALUES 
    ('SUP_001', 'EcoTech Plastics Ltd', 'Germany'),
    ('SUP_002', 'Global Logistics Corp', 'USA'),
    ('SUP_003', 'AluMax Europe', 'France'),
    ('SUP_004', 'SinoMaterials', 'China'),
    ('SUP_005', 'Iberia Energy Partners', 'Spain'),
    ('SUP_006', 'PaperWrap Co', 'Portugal')
) AS t(supplier_id, supplier_name, country);

-- Factores de Emisión Oficiales (Estructura real basada en EPA GHG Emission Factors Hub & Defra)
CREATE OR REPLACE TABLE dim_emission_factors AS
SELECT 
    factor_id::VARCHAR AS factor_id,
    scope::VARCHAR AS scope,
    category::VARCHAR AS category, -- 'Electricity', 'Natural Gas', 'Flight', 'Material'
    unit::VARCHAR AS unit,         -- 'kWh', 'm3', 'pkm', 'kg'
    factor_kg_co2e::DOUBLE AS factor_kg_co2e,
    year::INT AS year,
    region_applicable::VARCHAR AS region_applicable
FROM (VALUES 
    -- Scope 2: Mixes eléctricos por país (Datos de intensidad basados en EEA/Our World in Data)
    ('EF_ELEC_ES_2025', 'Scope 2', 'Electricity', 'kWh', 0.190, 2025, 'Spain'),
    ('EF_ELEC_FR_2025', 'Scope 2', 'Electricity', 'kWh', 0.052, 2025, 'France'), -- Baja por nuclear
    ('EF_ELEC_DE_2025', 'Scope 2', 'Electricity', 'kWh', 0.380, 2025, 'Germany'),
    ('EF_ELEC_US_2025', 'Scope 2', 'Electricity', 'kWh', 0.365, 2025, 'USA'),
    -- Scope 1: Combustibles fósiles directos
    ('EF_GAS_GLOBAL_2025', 'Scope 1', 'Natural Gas', 'm3', 2.022, 2025, 'Global'),
    ('EF_DIESEL_GLOBAL_2025', 'Scope 1', 'Diesel', 'Liters', 2.680, 2025, 'Global'),
    -- Scope 3: Viajes corporativos y Materiales comprado
    ('EF_FLIGHT_SHORT_2025', 'Scope 3', 'Flight', 'pkm', 0.245, 2025, 'Global'), -- Passenger-kilometer
    ('EF_FLIGHT_LONG_2025', 'Scope 3', 'Flight', 'pkm', 0.182, 2025, 'Global'),
    ('EF_MAT_ALU_2025', 'Scope 3', 'Material', 'kg', 8.710, 2025, 'Global'),
    ('EF_MAT_PLASTIC_2025', 'Scope 3', 'Material', 'kg', 3.120, 2025, 'Global')
) AS t(factor_id, scope, category, unit, factor_kg_co2e, year, region_applicable);

-- 2. Crear las tablas de Hechos (Fact Tables de operaciones del ERP)

-- Facturas de Utilities (Energía, gas, agua consumida en las plantas). Contiene datos corruptos/duplicados para limpieza.
CREATE OR REPLACE TABLE fact_utility_bills AS
SELECT 
    bill_id::VARCHAR AS bill_id,
    facility_id::VARCHAR AS facility_id,
    resource_type::VARCHAR AS resource_type, -- 'Electricity', 'Natural Gas', 'Water'
    start_date::DATE AS start_date,
    end_date::DATE AS end_date,
    consumption_value::DOUBLE AS consumption_value,
    unit::VARCHAR AS unit,
    cost_eur::DOUBLE AS cost_eur
FROM (VALUES 
    -- Consumos correctos Barcelona HQ
    ('B_001', 'FAC_001', 'Electricity', '2025-01-01'::DATE, '2025-01-31'::DATE, 12500.0, 'kWh', 2500.0),
    ('B_002', 'FAC_001', 'Electricity', '2025-02-01'::DATE, '2025-02-28'::DATE, 11800.0, 'kWh', 2400.0),
    ('B_003', 'FAC_001', 'Natural Gas', '2025-01-01'::DATE, '2025-01-31'::DATE, 450.0, 'm3', 900.0),
    -- Lyon Plant (Gran consumo)
    ('B_004', 'FAC_003', 'Electricity', '2025-01-01'::DATE, '2025-01-31'::DATE, 89000.0, 'kWh', 16000.0),
    ('B_005', 'FAC_003', 'Electricity', '2025-02-01'::DATE, '2025-02-28'::DATE, 91000.0, 'kWh', 16500.0),
    -- DATA QUALITY ISSUES ADREDE (Para evaluar tu nivel técnico):
    -- Registro duplicado exacto
    ('B_001', 'FAC_001', 'Electricity', '2025-01-01'::DATE, '2025-01-31'::DATE, 12500.0, 'kWh', 2500.0),
    -- Lectura solapada temporalmente (Error de inserción en el ERP)
    ('B_006', 'FAC_001', 'Electricity', '2025-01-15'::DATE, '2025-02-15'::DATE, 5000.0, 'kWh', 1000.0),
    -- Consumo anómalo / Outlier negativo (Error de digitación humana)
    ('B_007', 'FAC_002', 'Electricity', '2025-01-01'::DATE, '2025-01-31'::DATE, -1500.0, 'kWh', 300.0),
    -- Valor nulo crítico en métrica de sostenibilidad
    ('B_008', 'FAC_005', 'Electricity', '2025-01-01'::DATE, '2025-01-31'::DATE, NULL, 'kWh', 1200.0)
) AS t(bill_id, facility_id, resource_type, start_date, end_date, consumption_value, unit, cost_eur);

-- Compras de Materiales de la Cadena de Suministro (Scope 3 - Upstream)
CREATE OR REPLACE TABLE fact_purchases_scope3 AS
SELECT 
    purchase_id::VARCHAR AS purchase_id,
    supplier_id::VARCHAR AS supplier_id,
    material_type::VARCHAR AS material_type,
    quantity_kg::DOUBLE AS quantity_kg,
    purchase_date::DATE AS purchase_date,
    spend_eur::DOUBLE AS spend_eur
FROM (VALUES 
    ('P_001', 'SUP_001', 'Plastic', 5000.0, '2025-01-10'::DATE, 15000.0),
    ('P_002', 'SUP_003', 'Aluminum', 12000.0, '2025-01-15'::DATE, 48000.0),
    ('P_003', 'SUP_004', 'Plastic', 25000.0, '2025-02-02'::DATE, 60000.0),
    -- Caso de mala calidad: Proveedor huérfano (No existe en dim_suppliers, rompe integridad referencial)
    ('P_004', 'SUP_999', 'Aluminum', 1500.0, '2025-02-20'::DATE, 7000.0)
) AS t(purchase_id, supplier_id, material_type, quantity_kg, purchase_date, spend_eur);

-- Viajes Corporativos (Scope 3 - Business Travel. Extraído de la API de la agencia de viajes)
CREATE OR REPLACE TABLE fact_travel_hr AS
SELECT 
    travel_id::VARCHAR AS travel_id,
    facility_id::VARCHAR AS facility_id, -- Oficina de origen del empleado
    distance_km::DOUBLE AS distance_km,
    travel_type::VARCHAR AS travel_type,  -- 'Short Haul', 'Long Haul'
    booking_date::DATE AS booking_date
FROM (VALUES 
    ('T_001', 'FAC_001', 650.0, 'Short Haul', '2025-01-12'::DATE),
    ('T_002', 'FAC_001', 5800.0, 'Long Haul', '2025-01-20'::DATE),
    ('T_003', 'FAC_005', 1200.0, 'Short Haul', '2025-02-05'::DATE),
    ('T_004', 'FAC_002', 450.0, 'Short Haul', '2025-02-18'::DATE)
) AS t(travel_id, facility_id, distance_km, travel_type, booking_date);