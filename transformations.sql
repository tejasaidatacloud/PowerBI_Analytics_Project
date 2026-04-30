-- =============================================================================
-- POWER BI ANALYTICS PROJECT — SQL TRANSFORMATION SCRIPTS
-- Schema: ANALYTICS_DW.GOLD
-- Description: ETL logic moving data from Silver (cleaned) to Gold (analytics-
--              ready) layer. Includes staging views, aggregation layers, and
--              KPI pre-computation for improved Power BI performance.
-- =============================================================================

USE DATABASE ANALYTICS_DW;
USE SCHEMA   GOLD;

-- =============================================================================
-- SECTION 1 — DATE DIMENSION POPULATION
-- Spine-based generation: creates one row per calendar day 2020–2030
-- =============================================================================

INSERT OVERWRITE INTO DIM_DATE
WITH DATE_SPINE AS (
    SELECT
        DATEADD(DAY, SEQ4(), '2020-01-01'::DATE) AS FULL_DATE
    FROM TABLE(GENERATOR(ROWCOUNT => 4018))   -- 11 years × ~365.25
    WHERE FULL_DATE <= '2030-12-31'
)
SELECT
    TO_NUMBER(TO_CHAR(FULL_DATE, 'YYYYMMDD'))               AS DATE_KEY,
    FULL_DATE,
    YEAR(FULL_DATE)                                          AS YEAR,
    QUARTER(FULL_DATE)                                       AS QUARTER,
    'Q' || QUARTER(FULL_DATE)                                AS QUARTER_NAME,
    MONTH(FULL_DATE)                                         AS MONTH,
    MONTHNAME(FULL_DATE)                                     AS MONTH_NAME,
    LEFT(MONTHNAME(FULL_DATE), 3)                            AS MONTH_SHORT,
    WEEKOFYEAR(FULL_DATE)                                    AS WEEK_OF_YEAR,
    DAYOFMONTH(FULL_DATE)                                    AS DAY_OF_MONTH,
    DAYOFWEEKISO(FULL_DATE)                                  AS DAY_OF_WEEK,   -- 1=Mon
    DAYNAME(FULL_DATE)                                       AS DAY_NAME,
    LEFT(DAYNAME(FULL_DATE), 3)                              AS DAY_SHORT,
    DAYOFWEEKISO(FULL_DATE) IN (6, 7)                        AS IS_WEEKEND,
    FALSE                                                    AS IS_HOLIDAY,    -- Update manually / via ref table
    YEAR(FULL_DATE)                                          AS FISCAL_YEAR,   -- Adjust if fiscal ≠ calendar
    QUARTER(FULL_DATE)                                       AS FISCAL_QUARTER,
    TO_CHAR(FULL_DATE, 'YYYY-MM')                            AS YEAR_MONTH,
    CURRENT_TIMESTAMP()                                      AS CREATED_AT
FROM DATE_SPINE;


-- =============================================================================
-- SECTION 2 — STAGING VIEWS (Silver → Gold transformation layer)
-- These views sit between the Silver (cleaned) layer and Gold inserts.
-- =============================================================================

-- 2a. Staged customers from CRM Silver
CREATE OR REPLACE VIEW VW_STAGE_CUSTOMER AS
SELECT
    c.customer_id,
    INITCAP(TRIM(c.customer_name))                           AS customer_name,
    LOWER(TRIM(c.email))                                     AS email,
    REGEXP_REPLACE(c.phone, '[^0-9+]', '')                   AS phone,
    COALESCE(c.segment, 'Unknown')                           AS segment,
    c.industry,
    r.region_key,
    c.city,
    c.state,
    UPPER(TRIM(c.country))                                   AS country,
    c.postal_code,
    TRY_TO_DATE(c.acquisition_date, 'YYYY-MM-DD')            AS acquisition_date,
    c.acquisition_channel,
    COALESCE(c.is_active, TRUE)                              AS is_active,
    CASE
        WHEN c.lifetime_value >= 100000 THEN 'Gold'
        WHEN c.lifetime_value >= 25000  THEN 'Silver'
        ELSE 'Bronze'
    END                                                      AS customer_tier,
    c.lifetime_value
FROM ANALYTICS_DW.SILVER.CUSTOMERS c
LEFT JOIN DIM_REGION r ON UPPER(c.country) = UPPER(r.country)
WHERE c.customer_id IS NOT NULL
  AND c.customer_name IS NOT NULL;


-- 2b. Staged products from ERP Silver
CREATE OR REPLACE VIEW VW_STAGE_PRODUCT AS
SELECT
    p.product_id,
    TRIM(p.product_name)                                     AS product_name,
    p.sku,
    COALESCE(p.category, 'Uncategorised')                    AS category,
    p.sub_category,
    p.brand,
    ROUND(p.unit_cost,  4)                                   AS unit_cost,
    ROUND(p.unit_price, 4)                                   AS unit_price,
    ROUND((p.unit_price - p.unit_cost) / NULLIF(p.unit_price, 0), 4) AS standard_margin,
    COALESCE(p.is_active, TRUE)                              AS is_active,
    TRY_TO_DATE(p.launch_date, 'YYYY-MM-DD')                 AS launch_date,
    TRY_TO_DATE(p.discontinue_date, 'YYYY-MM-DD')            AS discontinue_date
FROM ANALYTICS_DW.SILVER.PRODUCTS p
WHERE p.product_id IS NOT NULL
  AND p.unit_cost  IS NOT NULL
  AND p.unit_price IS NOT NULL
  AND p.unit_price > 0;


-- 2c. Staged sales orders from order-management Silver
CREATE OR REPLACE VIEW VW_STAGE_SALES AS
SELECT
    o.order_id,
    o.order_line_id,
    TO_NUMBER(TO_CHAR(TRY_TO_DATE(o.order_date, 'YYYY-MM-DD'), 'YYYYMMDD'))  AS date_key,
    c.customer_key,
    p.product_key,
    r.region_key,
    e.employee_key,
    COALESCE(o.quantity, 1)                                   AS quantity,
    ROUND(o.unit_price, 4)                                    AS unit_price,
    ROUND(COALESCE(o.discount_pct, 0), 4)                     AS discount_pct,
    ROUND(o.quantity * o.unit_price, 2)                       AS gross_revenue,
    ROUND(o.quantity * o.unit_price * COALESCE(o.discount_pct, 0), 2) AS discount_amount,
    ROUND(o.quantity * o.unit_price * (1 - COALESCE(o.discount_pct, 0)), 2) AS net_revenue,
    ROUND(o.quantity * p_dim.unit_cost, 2)                    AS cogs,
    ROUND(
        o.quantity * o.unit_price * (1 - COALESCE(o.discount_pct, 0))
        - o.quantity * p_dim.unit_cost,
    2)                                                        AS gross_profit,
    COALESCE(o.order_status, 'Unknown')                       AS order_status,
    o.channel,
    TO_NUMBER(TO_CHAR(TRY_TO_DATE(o.ship_date, 'YYYY-MM-DD'), 'YYYYMMDD'))  AS ship_date_key
FROM ANALYTICS_DW.SILVER.ORDERS o
JOIN DIM_CUSTOMER  c      ON o.customer_id  = c.customer_id
JOIN DIM_PRODUCT   p_dim  ON o.product_id   = p_dim.product_id
JOIN DIM_PRODUCT   p      ON o.product_id   = p.product_id    -- aliased for key lookup
JOIN DIM_REGION    r      ON o.region_id    = r.region_id
JOIN DIM_EMPLOYEE  e      ON o.employee_id  = e.employee_id
WHERE o.order_line_id IS NOT NULL
  AND o.quantity > 0
  AND o.unit_price > 0;


-- =============================================================================
-- SECTION 3 — GOLD LAYER UPSERTS (MERGE INTO fact tables)
-- =============================================================================

-- 3a. Upsert FACT_SALES (incremental merge on ORDER_LINE_ID)
MERGE INTO FACT_SALES tgt
USING VW_STAGE_SALES src
ON tgt.ORDER_LINE_ID = src.order_line_id
WHEN MATCHED AND (
       tgt.NET_REVENUE     <> src.net_revenue
    OR tgt.ORDER_STATUS    <> src.order_status
    OR tgt.SHIP_DATE_KEY   <> src.ship_date_key
) THEN UPDATE SET
    tgt.QUANTITY        = src.quantity,
    tgt.UNIT_PRICE      = src.unit_price,
    tgt.DISCOUNT_PCT    = src.discount_pct,
    tgt.GROSS_REVENUE   = src.gross_revenue,
    tgt.DISCOUNT_AMOUNT = src.discount_amount,
    tgt.NET_REVENUE     = src.net_revenue,
    tgt.COGS            = src.cogs,
    tgt.GROSS_PROFIT    = src.gross_profit,
    tgt.ORDER_STATUS    = src.order_status,
    tgt.SHIP_DATE_KEY   = src.ship_date_key,
    tgt.UPDATED_AT      = CURRENT_TIMESTAMP()
WHEN NOT MATCHED THEN INSERT (
    ORDER_ID, ORDER_LINE_ID, DATE_KEY, CUSTOMER_KEY, PRODUCT_KEY,
    REGION_KEY, EMPLOYEE_KEY, QUANTITY, UNIT_PRICE, DISCOUNT_PCT,
    GROSS_REVENUE, DISCOUNT_AMOUNT, NET_REVENUE, COGS, GROSS_PROFIT,
    ORDER_STATUS, CHANNEL, SHIP_DATE_KEY
) VALUES (
    src.order_id, src.order_line_id, src.date_key, src.customer_key, src.product_key,
    src.region_key, src.employee_key, src.quantity, src.unit_price, src.discount_pct,
    src.gross_revenue, src.discount_amount, src.net_revenue, src.cogs, src.gross_profit,
    src.order_status, src.channel, src.ship_date_key
);


-- =============================================================================
-- SECTION 4 — KPI PRE-AGGREGATION VIEWS (Power BI performance layer)
-- These views pre-compute heavy aggregations so Power BI queries run fast.
-- =============================================================================

-- 4a. Monthly Revenue & Profit Summary
CREATE OR REPLACE VIEW VW_KPI_MONTHLY_REVENUE AS
SELECT
    d.YEAR,
    d.QUARTER_NAME,
    d.MONTH,
    d.MONTH_NAME,
    d.YEAR_MONTH,
    r.REGION_NAME,
    r.COUNTRY,
    r.CONTINENT,
    p.CATEGORY,
    p.SUB_CATEGORY,
    c.SEGMENT                                                  AS CUSTOMER_SEGMENT,
    COUNT(DISTINCT fs.ORDER_ID)                                AS TOTAL_ORDERS,
    SUM(fs.QUANTITY)                                           AS TOTAL_UNITS_SOLD,
    SUM(fs.GROSS_REVENUE)                                      AS GROSS_REVENUE,
    SUM(fs.DISCOUNT_AMOUNT)                                    AS TOTAL_DISCOUNTS,
    SUM(fs.NET_REVENUE)                                        AS NET_REVENUE,
    SUM(fs.COGS)                                               AS TOTAL_COGS,
    SUM(fs.GROSS_PROFIT)                                       AS GROSS_PROFIT,
    ROUND(SUM(fs.GROSS_PROFIT) / NULLIF(SUM(fs.NET_REVENUE), 0) * 100, 2) AS GROSS_MARGIN_PCT,
    COUNT(DISTINCT fs.CUSTOMER_KEY)                            AS UNIQUE_CUSTOMERS,
    ROUND(SUM(fs.NET_REVENUE) / NULLIF(COUNT(DISTINCT fs.ORDER_ID), 0), 2) AS AVG_ORDER_VALUE
FROM FACT_SALES     fs
JOIN DIM_DATE       d ON fs.DATE_KEY      = d.DATE_KEY
JOIN DIM_REGION     r ON fs.REGION_KEY    = r.REGION_KEY
JOIN DIM_PRODUCT    p ON fs.PRODUCT_KEY   = p.PRODUCT_KEY
JOIN DIM_CUSTOMER   c ON fs.CUSTOMER_KEY  = c.CUSTOMER_KEY
WHERE fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11;


-- 4b. Employee / Sales Rep Performance Summary
CREATE OR REPLACE VIEW VW_KPI_EMPLOYEE_PERFORMANCE AS
SELECT
    d.YEAR,
    d.QUARTER_NAME,
    d.YEAR_MONTH,
    e.EMPLOYEE_ID,
    e.EMPLOYEE_NAME,
    e.DEPARTMENT,
    e.JOB_TITLE,
    r.REGION_NAME,
    COUNT(DISTINCT fs.ORDER_ID)                                AS TOTAL_ORDERS,
    SUM(fs.NET_REVENUE)                                        AS NET_REVENUE,
    SUM(fs.GROSS_PROFIT)                                       AS GROSS_PROFIT,
    ROUND(SUM(fs.GROSS_PROFIT) / NULLIF(SUM(fs.NET_REVENUE), 0) * 100, 2) AS MARGIN_PCT,
    COUNT(DISTINCT fs.CUSTOMER_KEY)                            AS CUSTOMERS_SERVED,
    ROUND(SUM(fs.NET_REVENUE) / NULLIF(COUNT(DISTINCT fs.ORDER_ID), 0), 2) AS AVG_DEAL_SIZE
FROM FACT_SALES     fs
JOIN DIM_DATE       d ON fs.DATE_KEY      = d.DATE_KEY
JOIN DIM_EMPLOYEE   e ON fs.EMPLOYEE_KEY  = e.EMPLOYEE_KEY
JOIN DIM_REGION     r ON fs.REGION_KEY    = r.REGION_KEY
WHERE fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY 1, 2, 3, 4, 5, 6, 7, 8;


-- 4c. Operational KPI Summary (SLA, CSAT, Volume)
CREATE OR REPLACE VIEW VW_KPI_OPERATIONS AS
SELECT
    d.YEAR,
    d.QUARTER_NAME,
    d.YEAR_MONTH,
    r.REGION_NAME,
    r.COUNTRY,
    e.DEPARTMENT,
    fo.OPERATION_TYPE,
    fo.PRIORITY,
    COUNT(fo.OPERATION_KEY)                                    AS TOTAL_OPERATIONS,
    SUM(fo.VOLUME)                                             AS TOTAL_VOLUME,
    SUM(CASE WHEN fo.SLA_MET = TRUE  THEN 1 ELSE 0 END)        AS SLA_MET_COUNT,
    SUM(CASE WHEN fo.SLA_MET = FALSE THEN 1 ELSE 0 END)        AS SLA_BREACHED_COUNT,
    ROUND(
        SUM(CASE WHEN fo.SLA_MET = TRUE THEN 1 ELSE 0 END)
        / NULLIF(COUNT(fo.OPERATION_KEY), 0) * 100, 2)         AS SLA_COMPLIANCE_PCT,
    ROUND(AVG(fo.RESOLUTION_TIME_HRS), 2)                      AS AVG_RESOLUTION_HRS,
    ROUND(AVG(fo.SATISFACTION_SCORE), 2)                       AS AVG_CSAT,
    SUM(fo.COST_OF_OPERATION)                                  AS TOTAL_OPERATIONAL_COST
FROM FACT_OPERATIONS fo
JOIN DIM_DATE        d ON fo.DATE_KEY      = d.DATE_KEY
JOIN DIM_REGION      r ON fo.REGION_KEY    = r.REGION_KEY
JOIN DIM_EMPLOYEE    e ON fo.EMPLOYEE_KEY  = e.EMPLOYEE_KEY
GROUP BY 1, 2, 3, 4, 5, 6, 7, 8;


-- 4d. Product Performance Summary
CREATE OR REPLACE VIEW VW_KPI_PRODUCT_PERFORMANCE AS
SELECT
    d.YEAR,
    d.QUARTER_NAME,
    d.YEAR_MONTH,
    p.CATEGORY,
    p.SUB_CATEGORY,
    p.BRAND,
    p.PRODUCT_ID,
    p.PRODUCT_NAME,
    COUNT(DISTINCT fs.ORDER_ID)                                AS ORDER_COUNT,
    SUM(fs.QUANTITY)                                           AS UNITS_SOLD,
    SUM(fs.NET_REVENUE)                                        AS NET_REVENUE,
    SUM(fs.GROSS_PROFIT)                                       AS GROSS_PROFIT,
    ROUND(SUM(fs.GROSS_PROFIT) / NULLIF(SUM(fs.NET_REVENUE), 0) * 100, 2) AS MARGIN_PCT,
    RANK() OVER (PARTITION BY d.YEAR, d.QUARTER_NAME
                 ORDER BY SUM(fs.NET_REVENUE) DESC)            AS REVENUE_RANK
FROM FACT_SALES     fs
JOIN DIM_DATE       d ON fs.DATE_KEY     = d.DATE_KEY
JOIN DIM_PRODUCT    p ON fs.PRODUCT_KEY  = p.PRODUCT_KEY
WHERE fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY 1, 2, 3, 4, 5, 6, 7, 8;


-- =============================================================================
-- SECTION 5 — ANALYTICAL QUERY EXAMPLES
-- Ad-hoc queries that demonstrate the analytical capability of the model.
-- =============================================================================

-- 5a. Month-over-Month Revenue Growth
WITH MONTHLY AS (
    SELECT
        YEAR_MONTH,
        SUM(NET_REVENUE) AS NET_REVENUE
    FROM VW_KPI_MONTHLY_REVENUE
    GROUP BY YEAR_MONTH
),
MOM AS (
    SELECT
        YEAR_MONTH,
        NET_REVENUE,
        LAG(NET_REVENUE) OVER (ORDER BY YEAR_MONTH)           AS PREV_MONTH_REVENUE
    FROM MONTHLY
)
SELECT
    YEAR_MONTH,
    NET_REVENUE,
    PREV_MONTH_REVENUE,
    ROUND((NET_REVENUE - PREV_MONTH_REVENUE) / NULLIF(PREV_MONTH_REVENUE, 0) * 100, 2) AS MOM_GROWTH_PCT
FROM MOM
ORDER BY YEAR_MONTH;


-- 5b. Year-to-Date Revenue (current year)
SELECT
    d.YEAR_MONTH,
    SUM(fs.NET_REVENUE)                                        AS MONTHLY_REVENUE,
    SUM(SUM(fs.NET_REVENUE)) OVER (
        PARTITION BY d.YEAR
        ORDER BY d.YEAR_MONTH
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                                          AS YTD_REVENUE
FROM FACT_SALES fs
JOIN DIM_DATE   d ON fs.DATE_KEY = d.DATE_KEY
WHERE d.YEAR = YEAR(CURRENT_DATE())
  AND fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY d.YEAR_MONTH, d.YEAR
ORDER BY d.YEAR_MONTH;


-- 5c. Top 10 customers by revenue (current year)
SELECT
    c.CUSTOMER_NAME,
    c.SEGMENT,
    c.CUSTOMER_TIER,
    r.REGION_NAME,
    SUM(fs.NET_REVENUE)    AS NET_REVENUE,
    SUM(fs.GROSS_PROFIT)   AS GROSS_PROFIT,
    COUNT(DISTINCT fs.ORDER_ID) AS ORDER_COUNT
FROM FACT_SALES    fs
JOIN DIM_DATE      d ON fs.DATE_KEY     = d.DATE_KEY
JOIN DIM_CUSTOMER  c ON fs.CUSTOMER_KEY = c.CUSTOMER_KEY
JOIN DIM_REGION    r ON fs.REGION_KEY   = r.REGION_KEY
WHERE d.YEAR = YEAR(CURRENT_DATE())
  AND fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY c.CUSTOMER_NAME, c.SEGMENT, c.CUSTOMER_TIER, r.REGION_NAME
ORDER BY NET_REVENUE DESC
LIMIT 10;


-- 5d. SLA Compliance Rate by Region and Priority
SELECT
    r.REGION_NAME,
    fo.PRIORITY,
    COUNT(*)                                                   AS TOTAL_TICKETS,
    SUM(CASE WHEN fo.SLA_MET THEN 1 ELSE 0 END)                AS MET,
    ROUND(SUM(CASE WHEN fo.SLA_MET THEN 1 ELSE 0 END)
          / COUNT(*) * 100, 2)                                 AS SLA_PCT
FROM FACT_OPERATIONS fo
JOIN DIM_REGION      r ON fo.REGION_KEY = r.REGION_KEY
WHERE fo.STATUS = 'Closed'
GROUP BY r.REGION_NAME, fo.PRIORITY
ORDER BY r.REGION_NAME, fo.PRIORITY;


-- 5e. Rolling 3-month average revenue per region
SELECT
    d.YEAR_MONTH,
    r.REGION_NAME,
    SUM(fs.NET_REVENUE)                                        AS MONTHLY_REVENUE,
    ROUND(AVG(SUM(fs.NET_REVENUE)) OVER (
        PARTITION BY r.REGION_NAME
        ORDER BY d.YEAR_MONTH
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2)                                                      AS ROLLING_3M_AVG
FROM FACT_SALES  fs
JOIN DIM_DATE    d ON fs.DATE_KEY   = d.DATE_KEY
JOIN DIM_REGION  r ON fs.REGION_KEY = r.REGION_KEY
WHERE fs.ORDER_STATUS NOT IN ('Cancelled', 'Returned')
GROUP BY d.YEAR_MONTH, r.REGION_NAME
ORDER BY r.REGION_NAME, d.YEAR_MONTH;
