-- =============================================================================
-- POWER BI ANALYTICS PROJECT — SNOWFLAKE GOLD LAYER SCHEMA
-- Schema: ANALYTICS_GOLD
-- Description: Star-schema DDL for end-to-end BI reporting layer.
--              All tables reside in the curated Gold layer and are
--              ready for direct consumption by Power BI.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS ANALYTICS_DW;
CREATE SCHEMA  IF NOT EXISTS ANALYTICS_DW.GOLD;

USE DATABASE ANALYTICS_DW;
USE SCHEMA   GOLD;

-- =============================================================================
-- DIMENSION TABLES
-- =============================================================================

-- -----------------------------------------------------------------------------
-- DIM_DATE  — Standard date dimension with full calendar attributes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE DIM_DATE (
    DATE_KEY          INTEGER       NOT NULL PRIMARY KEY,   -- YYYYMMDD surrogate key
    FULL_DATE         DATE          NOT NULL,
    YEAR              SMALLINT      NOT NULL,
    QUARTER           TINYINT       NOT NULL,               -- 1-4
    QUARTER_NAME      VARCHAR(6)    NOT NULL,               -- Q1-Q4
    MONTH             TINYINT       NOT NULL,               -- 1-12
    MONTH_NAME        VARCHAR(12)   NOT NULL,
    MONTH_SHORT       VARCHAR(3)    NOT NULL,               -- Jan, Feb …
    WEEK_OF_YEAR      TINYINT       NOT NULL,               -- 1-53
    DAY_OF_MONTH      TINYINT       NOT NULL,
    DAY_OF_WEEK       TINYINT       NOT NULL,               -- 1=Mon … 7=Sun
    DAY_NAME          VARCHAR(12)   NOT NULL,
    DAY_SHORT         VARCHAR(3)    NOT NULL,               -- Mon, Tue …
    IS_WEEKEND        BOOLEAN       NOT NULL DEFAULT FALSE,
    IS_HOLIDAY        BOOLEAN       NOT NULL DEFAULT FALSE,
    FISCAL_YEAR       SMALLINT,                             -- Fiscal year (if different)
    FISCAL_QUARTER    TINYINT,
    YEAR_MONTH        VARCHAR(7)    NOT NULL,               -- YYYY-MM
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Standard calendar dimension. Covers 2020-01-01 to 2030-12-31.';


-- -----------------------------------------------------------------------------
-- DIM_CUSTOMER  — Customer master with segmentation attributes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE DIM_CUSTOMER (
    CUSTOMER_KEY      INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    CUSTOMER_ID       VARCHAR(20)   NOT NULL UNIQUE,        -- Business key
    CUSTOMER_NAME     VARCHAR(100)  NOT NULL,
    EMAIL             VARCHAR(150),
    PHONE             VARCHAR(30),
    SEGMENT           VARCHAR(50)   NOT NULL,               -- e.g. Enterprise, SMB, Consumer
    INDUSTRY          VARCHAR(80),
    REGION_KEY        INTEGER,                              -- FK → DIM_REGION
    CITY              VARCHAR(100),
    STATE             VARCHAR(100),
    COUNTRY           VARCHAR(80)   NOT NULL,
    POSTAL_CODE       VARCHAR(20),
    ACQUISITION_DATE  DATE,
    ACQUISITION_CHANNEL VARCHAR(60),                       -- e.g. Organic, Paid, Referral
    IS_ACTIVE         BOOLEAN       NOT NULL DEFAULT TRUE,
    CUSTOMER_TIER     VARCHAR(20),                         -- Gold, Silver, Bronze
    LIFETIME_VALUE    NUMBER(18,2),
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Customer dimension with segmentation, region, and tier attributes.';


-- -----------------------------------------------------------------------------
-- DIM_PRODUCT  — Product / service catalog
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE DIM_PRODUCT (
    PRODUCT_KEY       INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    PRODUCT_ID        VARCHAR(30)   NOT NULL UNIQUE,
    PRODUCT_NAME      VARCHAR(150)  NOT NULL,
    SKU               VARCHAR(50),
    CATEGORY          VARCHAR(80)   NOT NULL,
    SUB_CATEGORY      VARCHAR(80),
    BRAND             VARCHAR(80),
    UNIT_COST         NUMBER(12,4)  NOT NULL,
    UNIT_PRICE        NUMBER(12,4)  NOT NULL,
    STANDARD_MARGIN   NUMBER(7,4),                         -- (Price-Cost)/Price
    IS_ACTIVE         BOOLEAN       NOT NULL DEFAULT TRUE,
    LAUNCH_DATE       DATE,
    DISCONTINUE_DATE  DATE,
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Product catalog with pricing, category hierarchy, and margin attributes.';


-- -----------------------------------------------------------------------------
-- DIM_REGION  — Geographic hierarchy (Continent > Country > Region > City)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE DIM_REGION (
    REGION_KEY        INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    REGION_ID         VARCHAR(20)   NOT NULL UNIQUE,
    REGION_NAME       VARCHAR(80)   NOT NULL,
    COUNTRY           VARCHAR(80)   NOT NULL,
    COUNTRY_CODE      CHAR(2)       NOT NULL,               -- ISO 3166-1 alpha-2
    CONTINENT         VARCHAR(40)   NOT NULL,
    TIMEZONE          VARCHAR(60),
    CURRENCY_CODE     CHAR(3),                             -- ISO 4217
    IS_ACTIVE         BOOLEAN       NOT NULL DEFAULT TRUE,
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Geographic dimension supporting continent/country/region drill-down.';


-- -----------------------------------------------------------------------------
-- DIM_EMPLOYEE  — Employee / sales rep master
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE DIM_EMPLOYEE (
    EMPLOYEE_KEY      INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    EMPLOYEE_ID       VARCHAR(20)   NOT NULL UNIQUE,
    EMPLOYEE_NAME     VARCHAR(100)  NOT NULL,
    EMAIL             VARCHAR(150),
    DEPARTMENT        VARCHAR(80)   NOT NULL,
    JOB_TITLE         VARCHAR(100),
    MANAGER_ID        VARCHAR(20),                         -- Self-referencing (business key)
    HIRE_DATE         DATE          NOT NULL,
    TERMINATION_DATE  DATE,
    IS_ACTIVE         BOOLEAN       NOT NULL DEFAULT TRUE,
    REGION_KEY        INTEGER,                             -- FK → DIM_REGION (assigned territory)
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Employee/sales-rep dimension with department, manager, and territory.';


-- =============================================================================
-- FACT TABLES
-- =============================================================================

-- -----------------------------------------------------------------------------
-- FACT_SALES  — Core transactional sales fact table (grain: 1 row = 1 order line)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE FACT_SALES (
    SALE_KEY          INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    ORDER_ID          VARCHAR(30)   NOT NULL,               -- Business order identifier
    ORDER_LINE_ID     VARCHAR(40)   NOT NULL UNIQUE,        -- Business line identifier
    DATE_KEY          INTEGER       NOT NULL,               -- FK → DIM_DATE
    CUSTOMER_KEY      INTEGER       NOT NULL,               -- FK → DIM_CUSTOMER
    PRODUCT_KEY       INTEGER       NOT NULL,               -- FK → DIM_PRODUCT
    REGION_KEY        INTEGER       NOT NULL,               -- FK → DIM_REGION
    EMPLOYEE_KEY      INTEGER       NOT NULL,               -- FK → DIM_EMPLOYEE (sales rep)
    QUANTITY          INTEGER       NOT NULL,
    UNIT_PRICE        NUMBER(12,4)  NOT NULL,
    DISCOUNT_PCT      NUMBER(5,4)   NOT NULL DEFAULT 0,     -- 0.00 – 1.00
    GROSS_REVENUE     NUMBER(18,2)  NOT NULL,               -- QUANTITY × UNIT_PRICE
    DISCOUNT_AMOUNT   NUMBER(18,2)  NOT NULL DEFAULT 0,
    NET_REVENUE       NUMBER(18,2)  NOT NULL,               -- GROSS_REVENUE − DISCOUNT_AMOUNT
    COGS              NUMBER(18,2)  NOT NULL,               -- QUANTITY × UNIT_COST
    GROSS_PROFIT      NUMBER(18,2)  NOT NULL,               -- NET_REVENUE − COGS
    ORDER_STATUS      VARCHAR(30)   NOT NULL,               -- Pending, Shipped, Delivered, Returned
    CHANNEL           VARCHAR(50),                         -- Online, In-Store, Partner
    SHIP_DATE_KEY     INTEGER,                             -- FK → DIM_DATE
    CREATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT        TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Sales fact at order-line grain. Additive measures: QUANTITY, revenues, profit.';


-- -----------------------------------------------------------------------------
-- FACT_OPERATIONS  — Operational activities (e.g. support tickets, service tasks)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE FACT_OPERATIONS (
    OPERATION_KEY       INTEGER       NOT NULL PRIMARY KEY AUTOINCREMENT,
    OPERATION_ID        VARCHAR(30)   NOT NULL UNIQUE,
    DATE_KEY            INTEGER       NOT NULL,             -- FK → DIM_DATE (created date)
    CLOSE_DATE_KEY      INTEGER,                           -- FK → DIM_DATE (closed date)
    REGION_KEY          INTEGER       NOT NULL,             -- FK → DIM_REGION
    EMPLOYEE_KEY        INTEGER       NOT NULL,             -- FK → DIM_EMPLOYEE (assignee)
    CUSTOMER_KEY        INTEGER,                           -- FK → DIM_CUSTOMER (optional)
    OPERATION_TYPE      VARCHAR(60)   NOT NULL,             -- Support, Maintenance, Delivery, Audit
    PRIORITY            VARCHAR(20),                       -- Low, Medium, High, Critical
    STATUS              VARCHAR(30)   NOT NULL,             -- Open, In Progress, Resolved, Closed
    VOLUME              INTEGER       NOT NULL DEFAULT 1,   -- Number of units / tickets processed
    RESOLUTION_TIME_HRS NUMBER(10,2),                      -- Time-to-resolve in hours
    SLA_TARGET_HRS      NUMBER(10,2),                      -- SLA target in hours
    SLA_MET             BOOLEAN,                           -- TRUE if resolved within SLA
    SATISFACTION_SCORE  TINYINT,                           -- 1-5 CSAT score
    COST_OF_OPERATION   NUMBER(14,2),                      -- Operational cost incurred
    CREATED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    UPDATED_AT          TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Operational fact at activity grain. Tracks ops tasks, SLA compliance, and CSAT.';


-- =============================================================================
-- FOREIGN KEY CONSTRAINTS  (informational in Snowflake — not enforced)
-- =============================================================================

ALTER TABLE DIM_CUSTOMER     ADD CONSTRAINT fk_customer_region   FOREIGN KEY (REGION_KEY)   REFERENCES DIM_REGION(REGION_KEY)   NOT ENFORCED;
ALTER TABLE DIM_EMPLOYEE     ADD CONSTRAINT fk_employee_region   FOREIGN KEY (REGION_KEY)   REFERENCES DIM_REGION(REGION_KEY)   NOT ENFORCED;
ALTER TABLE FACT_SALES       ADD CONSTRAINT fk_sales_date        FOREIGN KEY (DATE_KEY)     REFERENCES DIM_DATE(DATE_KEY)       NOT ENFORCED;
ALTER TABLE FACT_SALES       ADD CONSTRAINT fk_sales_customer    FOREIGN KEY (CUSTOMER_KEY) REFERENCES DIM_CUSTOMER(CUSTOMER_KEY) NOT ENFORCED;
ALTER TABLE FACT_SALES       ADD CONSTRAINT fk_sales_product     FOREIGN KEY (PRODUCT_KEY)  REFERENCES DIM_PRODUCT(PRODUCT_KEY) NOT ENFORCED;
ALTER TABLE FACT_SALES       ADD CONSTRAINT fk_sales_region      FOREIGN KEY (REGION_KEY)   REFERENCES DIM_REGION(REGION_KEY)   NOT ENFORCED;
ALTER TABLE FACT_SALES       ADD CONSTRAINT fk_sales_employee    FOREIGN KEY (EMPLOYEE_KEY) REFERENCES DIM_EMPLOYEE(EMPLOYEE_KEY) NOT ENFORCED;
ALTER TABLE FACT_OPERATIONS  ADD CONSTRAINT fk_ops_date          FOREIGN KEY (DATE_KEY)     REFERENCES DIM_DATE(DATE_KEY)       NOT ENFORCED;
ALTER TABLE FACT_OPERATIONS  ADD CONSTRAINT fk_ops_region        FOREIGN KEY (REGION_KEY)   REFERENCES DIM_REGION(REGION_KEY)   NOT ENFORCED;
ALTER TABLE FACT_OPERATIONS  ADD CONSTRAINT fk_ops_employee      FOREIGN KEY (EMPLOYEE_KEY) REFERENCES DIM_EMPLOYEE(EMPLOYEE_KEY) NOT ENFORCED;
ALTER TABLE FACT_OPERATIONS  ADD CONSTRAINT fk_ops_customer      FOREIGN KEY (CUSTOMER_KEY) REFERENCES DIM_CUSTOMER(CUSTOMER_KEY) NOT ENFORCED;


-- =============================================================================
-- CLUSTERING KEYS  (Snowflake micro-partition optimization)
-- =============================================================================

ALTER TABLE FACT_SALES      CLUSTER BY (DATE_KEY, REGION_KEY);
ALTER TABLE FACT_OPERATIONS CLUSTER BY (DATE_KEY, REGION_KEY);


-- =============================================================================
-- TAGS / COMMENTS
-- =============================================================================

COMMENT ON TABLE DIM_DATE          IS 'Calendar dimension — populated via date-spine stored procedure.';
COMMENT ON TABLE DIM_CUSTOMER      IS 'Customer master dimension — sourced from CRM Silver layer.';
COMMENT ON TABLE DIM_PRODUCT       IS 'Product catalog dimension — sourced from ERP Silver layer.';
COMMENT ON TABLE DIM_REGION        IS 'Geographic dimension — static reference table.';
COMMENT ON TABLE DIM_EMPLOYEE      IS 'Employee dimension — sourced from HR Silver layer.';
COMMENT ON TABLE FACT_SALES        IS 'Primary sales fact — sourced from order management Silver layer.';
COMMENT ON TABLE FACT_OPERATIONS   IS 'Operations/service fact — sourced from ticketing Silver layer.';
