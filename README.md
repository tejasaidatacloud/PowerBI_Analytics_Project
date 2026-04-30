# Power BI Analytics Dashboard — Project Documentation

> **Stack:** Power BI · SQL · Snowflake · Star Schema Data Modeling  
> **Domain:** General / Mixed (Sales + Operations)  
> **Layer:** Gold (Analytics-Ready)

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Architecture](#2-architecture)
3. [Snowflake Gold Layer Schema](#3-snowflake-gold-layer-schema)
4. [Data Model Relationships](#4-data-model-relationships)
5. [ETL & Transformation Logic](#5-etl--transformation-logic)
6. [KPI Definitions](#6-kpi-definitions)
7. [Dashboard Layout Guide](#7-dashboard-layout-guide)
8. [DAX Measures Reference](#8-dax-measures-reference)
9. [Performance Optimization](#9-performance-optimization)
10. [Setup & Deployment](#10-setup--deployment)
11. [File Index](#11-file-index)

---

## 1. Project Overview

This project delivers a complete end-to-end Business Intelligence reporting layer built on top of a Snowflake cloud data warehouse. It simulates a real enterprise reporting system in which raw transactional data is transformed through a structured analytical model and surfaced through interactive Power BI dashboards for business decision-making.

**Goals:**
- Provide near real-time visibility into Sales and Operational KPIs
- Replace manual Excel-based reporting workflows with automated, governed dashboards
- Create a single source of truth for all reporting metrics
- Enable multi-level drill-down by time, region, product, and customer segment

**Stakeholders & audiences:**
- Executive leadership — high-level revenue, margin, and growth KPIs
- Sales managers — rep performance, deal pipeline, regional breakdown
- Operations managers — SLA compliance, resolution time, CSAT
- Finance — revenue trends, COGS, profitability analysis

---

## 2. Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                   Source Systems (Bronze)                   │
│    CRM  │  ERP  │  Order Mgmt  │  Ticketing  │  HR          │
└────────────────────────┬────────────────────────────────────┘
                         │  Raw ingestion
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                   Silver Layer (Cleaned)                    │
│   Deduplication · Type casting · Null handling · Joins      │
└────────────────────────┬────────────────────────────────────┘
                         │  SQL Transformations (transformations.sql)
                         ▼
┌─────────────────────────────────────────────────────────────┐
│               GOLD LAYER — ANALYTICS_DW.GOLD                │
│                                                             │
│  DIM_DATE   DIM_CUSTOMER   DIM_PRODUCT   DIM_REGION         │
│  DIM_EMPLOYEE   FACT_SALES   FACT_OPERATIONS                │
│                                                             │
│  KPI Views: VW_KPI_MONTHLY_REVENUE                          │
│             VW_KPI_EMPLOYEE_PERFORMANCE                     │
│             VW_KPI_OPERATIONS                               │
│             VW_KPI_PRODUCT_PERFORMANCE                      │
└────────────────────────┬────────────────────────────────────┘
                         │  Power BI DirectQuery / Import
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                  Power BI Semantic Model                    │
│          Relationships · DAX Measures · RLS Roles           │
└────────────────────────┬────────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────────┐
│               Power BI Dashboards (4 pages)                 │
│  Executive Summary │ Sales Performance │ Operations │ Products│
└─────────────────────────────────────────────────────────────┘
```

---

## 3. Snowflake Gold Layer Schema

All tables reside in `ANALYTICS_DW.GOLD`. The model follows a **Star Schema** design with two fact tables and five dimension tables.

### 3.1 Dimension Tables

#### DIM_DATE
Calendar dimension covering 2020–2030. Populated via a date-spine SQL procedure.

| Column | Type | Description |
|---|---|---|
| DATE_KEY | INTEGER (PK) | Surrogate key in YYYYMMDD format |
| FULL_DATE | DATE | Calendar date |
| YEAR | SMALLINT | 4-digit year |
| QUARTER / QUARTER_NAME | TINYINT / VARCHAR | e.g. 2 / "Q2" |
| MONTH / MONTH_NAME | TINYINT / VARCHAR | e.g. 6 / "June" |
| WEEK_OF_YEAR | TINYINT | ISO week number |
| DAY_OF_WEEK / DAY_NAME | TINYINT / VARCHAR | 1=Monday … 7=Sunday |
| IS_WEEKEND | BOOLEAN | Saturday or Sunday |
| IS_HOLIDAY | BOOLEAN | Manually flagged public holidays |
| FISCAL_YEAR / FISCAL_QUARTER | SMALLINT / TINYINT | Adjust if fiscal ≠ calendar |
| YEAR_MONTH | VARCHAR | "YYYY-MM" label for time-series charts |

#### DIM_CUSTOMER
Customer master sourced from the CRM Silver layer.

| Column | Type | Description |
|---|---|---|
| CUSTOMER_KEY | INTEGER (PK) | Surrogate key |
| CUSTOMER_ID | VARCHAR | Business key from source CRM |
| CUSTOMER_NAME | VARCHAR | Full name (INITCAP-normalised) |
| SEGMENT | VARCHAR | Enterprise / SMB / Consumer / Government / Non-Profit |
| INDUSTRY | VARCHAR | Customer's industry vertical |
| REGION_KEY | INTEGER (FK) | Links to DIM_REGION |
| ACQUISITION_DATE | DATE | First acquisition date |
| ACQUISITION_CHANNEL | VARCHAR | Organic / Paid / Referral / Social / Direct / Partner |
| CUSTOMER_TIER | VARCHAR | Gold / Silver / Bronze (derived from LIFETIME_VALUE) |
| LIFETIME_VALUE | NUMBER | Cumulative spend from source CRM |
| IS_ACTIVE | BOOLEAN | Active customer flag |

#### DIM_PRODUCT
Product and service catalog sourced from ERP Silver layer.

| Column | Type | Description |
|---|---|---|
| PRODUCT_KEY | INTEGER (PK) | Surrogate key |
| PRODUCT_ID | VARCHAR | Business key from source ERP |
| PRODUCT_NAME | VARCHAR | Descriptive product name |
| CATEGORY | VARCHAR | Software / Hardware / Services / Cloud |
| SUB_CATEGORY | VARCHAR | More granular grouping |
| BRAND | VARCHAR | Manufacturer or brand |
| UNIT_COST | NUMBER | Cost to company per unit |
| UNIT_PRICE | NUMBER | Standard selling price |
| STANDARD_MARGIN | NUMBER | (Price − Cost) / Price |
| IS_ACTIVE | BOOLEAN | Whether the product is currently sold |

#### DIM_REGION
Geographic hierarchy used for regional drill-down.

| Column | Type | Description |
|---|---|---|
| REGION_KEY | INTEGER (PK) | Surrogate key |
| REGION_ID | VARCHAR | Business region code |
| REGION_NAME | VARCHAR | Display name (e.g. "North America - East") |
| COUNTRY / COUNTRY_CODE | VARCHAR / CHAR(2) | ISO country name and alpha-2 code |
| CONTINENT | VARCHAR | Top-level geographic grouping |
| TIMEZONE | VARCHAR | IANA timezone string |
| CURRENCY_CODE | CHAR(3) | ISO 4217 currency code |

#### DIM_EMPLOYEE
Employee and sales-rep master sourced from HR Silver layer.

| Column | Type | Description |
|---|---|---|
| EMPLOYEE_KEY | INTEGER (PK) | Surrogate key |
| EMPLOYEE_ID | VARCHAR | HR business key |
| EMPLOYEE_NAME | VARCHAR | Full display name |
| DEPARTMENT | VARCHAR | Sales / Operations / Support / CS / Pre-Sales |
| JOB_TITLE | VARCHAR | Role within department |
| MANAGER_ID | VARCHAR | Business key of reporting manager |
| HIRE_DATE | DATE | Employment start date |
| REGION_KEY | INTEGER (FK) | Assigned territory region |
| IS_ACTIVE | BOOLEAN | Current employment status |

---

### 3.2 Fact Tables

#### FACT_SALES
Core transactional sales fact. **Grain: one row per order line item.**

| Column | Type | Description |
|---|---|---|
| SALE_KEY | INTEGER (PK) | Surrogate key |
| ORDER_ID | VARCHAR | Business order number (groups lines) |
| ORDER_LINE_ID | VARCHAR | Unique line-item identifier |
| DATE_KEY | INTEGER (FK) | Order date → DIM_DATE |
| CUSTOMER_KEY | INTEGER (FK) | → DIM_CUSTOMER |
| PRODUCT_KEY | INTEGER (FK) | → DIM_PRODUCT |
| REGION_KEY | INTEGER (FK) | Shipping region → DIM_REGION |
| EMPLOYEE_KEY | INTEGER (FK) | Sales rep → DIM_EMPLOYEE |
| QUANTITY | INTEGER | Units ordered |
| UNIT_PRICE | NUMBER | Actual selling price (may differ from list price) |
| DISCOUNT_PCT | NUMBER | Discount applied (0.00–1.00) |
| GROSS_REVENUE | NUMBER | QUANTITY × UNIT_PRICE |
| DISCOUNT_AMOUNT | NUMBER | GROSS_REVENUE × DISCOUNT_PCT |
| NET_REVENUE | NUMBER | GROSS_REVENUE − DISCOUNT_AMOUNT |
| COGS | NUMBER | QUANTITY × DIM_PRODUCT.UNIT_COST |
| GROSS_PROFIT | NUMBER | NET_REVENUE − COGS |
| ORDER_STATUS | VARCHAR | Pending / Shipped / Delivered / Returned |
| CHANNEL | VARCHAR | Online / In-Store / Partner / Direct |
| SHIP_DATE_KEY | INTEGER (FK) | Ship date → DIM_DATE |

#### FACT_OPERATIONS
Operational activity fact covering support, maintenance, delivery, and audit events. **Grain: one row per operational activity.**

| Column | Type | Description |
|---|---|---|
| OPERATION_KEY | INTEGER (PK) | Surrogate key |
| OPERATION_ID | VARCHAR | Business ticket/task identifier |
| DATE_KEY | INTEGER (FK) | Created date → DIM_DATE |
| CLOSE_DATE_KEY | INTEGER (FK) | Closed/resolved date → DIM_DATE |
| REGION_KEY | INTEGER (FK) | → DIM_REGION |
| EMPLOYEE_KEY | INTEGER (FK) | Assigned employee → DIM_EMPLOYEE |
| CUSTOMER_KEY | INTEGER (FK, nullable) | Related customer → DIM_CUSTOMER |
| OPERATION_TYPE | VARCHAR | Support Ticket / Maintenance / Delivery / Audit / Onboarding |
| PRIORITY | VARCHAR | Low / Medium / High / Critical |
| STATUS | VARCHAR | Open / In Progress / Resolved / Closed |
| VOLUME | INTEGER | Units/tickets processed |
| RESOLUTION_TIME_HRS | NUMBER | Actual time to resolve |
| SLA_TARGET_HRS | NUMBER | SLA threshold in hours |
| SLA_MET | BOOLEAN | TRUE if RESOLUTION_TIME ≤ SLA_TARGET |
| SATISFACTION_SCORE | TINYINT | 1–5 CSAT score (nullable if not yet closed) |
| COST_OF_OPERATION | NUMBER | Cost incurred for this activity |

---

## 4. Data Model Relationships

All relationships follow a **single-direction** filter flow from dimension to fact table, which is standard Star Schema best practice for Power BI performance.

```
DIM_DATE       ──(DATE_KEY)──►  FACT_SALES  ◄──(CUSTOMER_KEY)──  DIM_CUSTOMER
                                     │
DIM_PRODUCT   ──(PRODUCT_KEY)────────┤
                                     │
DIM_REGION    ──(REGION_KEY)─────────┤
                                     │
DIM_EMPLOYEE  ──(EMPLOYEE_KEY)───────┘

DIM_DATE       ──(DATE_KEY)──►  FACT_OPERATIONS  ◄──(REGION_KEY)──   DIM_REGION
                                        │
DIM_EMPLOYEE  ──(EMPLOYEE_KEY)──────────┤
                                        │
DIM_CUSTOMER  ──(CUSTOMER_KEY)──────────┘ (optional/nullable)
```

**Notes:**
- `DIM_DATE` connects to `FACT_SALES` twice: once via `DATE_KEY` (order date) and once via `SHIP_DATE_KEY` (ship date). Mark `DATE_KEY` as the **active** relationship; make `SHIP_DATE_KEY` inactive and use `USERELATIONSHIP()` in DAX where needed.
- `DIM_REGION` connects to `DIM_CUSTOMER` and `DIM_EMPLOYEE` as well (territory assignments). These are independent of the fact-table relationships.

---

## 5. ETL & Transformation Logic

All transformation logic lives in `transformations.sql` and is structured in five sections.

**Section 1 — Date Dimension Population:** A date-spine generator using Snowflake's `GENERATOR(ROWCOUNT)` function creates one row per calendar day from 2020 to 2030. All calendar attributes (quarter, week, day names, weekend flag) are derived in a single INSERT OVERWRITE.

**Section 2 — Staging Views (Silver → Gold):** Three views (`VW_STAGE_CUSTOMER`, `VW_STAGE_PRODUCT`, `VW_STAGE_SALES`) perform data cleaning and enrichment as the data moves from the Silver layer: INITCAP normalisation on names, LOWER on emails, regex stripping of phone numbers, NULL coalescing, and computed fields such as `STANDARD_MARGIN` and `COGS`.

**Section 3 — Gold Upserts:** A MERGE INTO statement on `FACT_SALES` using `ORDER_LINE_ID` as the natural key allows incremental loads — new rows are inserted, changed rows (status, revenue, ship date) are updated, and unchanged rows are untouched.

**Section 4 — KPI Pre-Aggregation Views:** Four analytical views (`VW_KPI_MONTHLY_REVENUE`, `VW_KPI_EMPLOYEE_PERFORMANCE`, `VW_KPI_OPERATIONS`, `VW_KPI_PRODUCT_PERFORMANCE`) pre-compute GROUP BY aggregations across all join paths. Power BI queries these views rather than joining raw fact and dimension tables directly, which dramatically reduces query complexity and load time.

**Section 5 — Analytical Query Examples:** Illustrative SQL queries demonstrate MoM growth with LAG(), YTD running totals with window functions, top-N customers, SLA compliance by region and priority, and rolling 3-month average revenue.

---

## 6. KPI Definitions

### Sales KPIs

| KPI | Definition | Good Direction |
|---|---|---|
| **Total Net Revenue** | SUM of NET_REVENUE (after discounts, excl. returns/cancellations) | ↑ Higher |
| **Gross Profit** | SUM of GROSS_PROFIT = Net Revenue − COGS | ↑ Higher |
| **Gross Margin %** | Gross Profit / Net Revenue | ↑ Higher (target: >40%) |
| **Average Order Value** | Net Revenue / Distinct Order Count | ↑ Higher |
| **YoY Revenue Growth** | (Current Period − Prior Period) / Prior Period | ↑ Higher |
| **MoM Revenue Growth** | (Current Month − Prior Month) / Prior Month | ↑ Higher |
| **Discount Rate** | Total Discounts / Gross Revenue | ↓ Lower |
| **Return Rate** | Returned Orders / Total Orders | ↓ Lower (target: <3%) |
| **Revenue per Customer** | Net Revenue / Active Customers | ↑ Higher |

### Operational KPIs

| KPI | Definition | Good Direction |
|---|---|---|
| **SLA Compliance %** | SLA_MET=TRUE / Total Operations | ↑ Higher (target: ≥90%) |
| **Avg Resolution Time** | AVG(RESOLUTION_TIME_HRS) | ↓ Lower |
| **Avg CSAT Score** | AVG(SATISFACTION_SCORE) [1–5 scale] | ↑ Higher (target: ≥4.0) |
| **Critical Ticket Volume** | Count where PRIORITY = 'Critical' | ↓ Lower |
| **Cost per Operation** | Total Operational Cost / Total Operations | ↓ Lower |
| **SLA Breached Count** | Count where SLA_MET = FALSE | ↓ Lower |

### Customer KPIs

| KPI | Definition | Good Direction |
|---|---|---|
| **Active Customers** | Distinct CUSTOMER_KEY in FACT_SALES | ↑ Higher |
| **New Customers** | Customers with first order in current period | ↑ Higher |
| **Gold Tier Revenue Share** | Revenue from Gold-tier customers / Total Revenue | ↑ Higher |
| **Avg Customer LTV** | AVG(DIM_CUSTOMER.LIFETIME_VALUE) | ↑ Higher |

---

## 7. Dashboard Layout Guide

The Power BI report contains **four pages**. Below is the recommended layout for each.

### Page 1 — Executive Summary

**Purpose:** High-level snapshot for C-suite; no more than 6 KPI cards plus 2 charts.

- Top row: KPI cards — Net Revenue | Gross Margin % | YoY Growth | AOV | Active Customers | SLA Compliance %
- Middle row (left): Clustered bar chart — Net Revenue by Region
- Middle row (right): Line chart — Monthly Net Revenue with Prior Year overlay
- Bottom: Slicers — Year | Quarter | Region | Customer Segment

### Page 2 — Sales Performance

**Purpose:** Detailed analysis for sales managers.

- Row 1: KPI cards — Net Revenue | Orders | Units Sold | Avg Deal Size | Discount Rate | Return Rate
- Row 2 (left): Matrix — Revenue by Employee × Month (with conditional formatting heat-map)
- Row 2 (right): Waterfall — Revenue decomposition (Gross → Discounts → Net)
- Row 3 (left): Scatter plot — Margin % vs Revenue by Product (sized by Units Sold)
- Row 3 (right): Bar chart — Top 10 Customers by Revenue
- Slicers: Year | Month | Region | Product Category | Sales Rep | Channel

### Page 3 — Operations

**Purpose:** SLA, CSAT, and operational efficiency for ops managers.

- Row 1: KPI cards — Total Operations | SLA Compliance % | Avg Resolution Hrs | Avg CSAT | SLA Breached | Cost per Op
- Row 2 (left): Stacked bar — Operation Volume by Type and Status
- Row 2 (right): Line chart — SLA Compliance % trend by Month
- Row 3 (left): Table — Operations by Priority with conditional bar on SLA %
- Row 3 (right): Map — Operations and Compliance by Region
- Slicers: Year | Month | Region | Priority | Operation Type | Employee

### Page 4 — Product Performance

**Purpose:** Category and product-level revenue and margin analysis.

- Row 1: KPI cards — Revenue | Gross Profit | Margin % | Units Sold | Categories
- Row 2: Treemap — Revenue by Category → Sub-Category → Product
- Row 3 (left): Bar chart — Top 10 Products by Revenue (ranked)
- Row 3 (right): Line chart — Units Sold trend by Category
- Row 4: Matrix — Product × Region revenue grid
- Slicers: Year | Quarter | Category | Brand | Region

---

## 8. DAX Measures Reference

All DAX measures are documented and ready to paste into Power BI in `dax_measures.md`. Key measure groups:

- **Revenue Measures** — Gross Revenue, Net Revenue, Discounts, AOV, Revenue per Unit
- **Profitability Measures** — COGS, Gross Profit, Gross Margin %, Net Margin %
- **Time Intelligence** — YTD, MTD, QTD, Prior Year, YoY Growth, MoM Growth, Running Total
- **Volume & Orders** — Total Orders, Units Sold, Active Customers, New Customers, Return Rate
- **Operational KPIs** — SLA Compliance %, Avg Resolution Time, Avg CSAT, Operational Cost
- **Customer KPIs** — LTV, Revenue per Customer, Gold Tier Share
- **Product KPIs** — Top Product Revenue, Product Margin %, Units Returned
- **UX Helpers** — Dynamic titles, period labels, blank guards, variance labels

---

## 9. Performance Optimization

### SQL Layer

The most expensive work is done before data reaches Power BI. The four `VW_KPI_*` views pre-aggregate all multi-table joins, so Power BI queries only need to filter and sum pre-computed groups rather than joining across millions of rows at query time.

`FACT_SALES` and `FACT_OPERATIONS` are clustered by `(DATE_KEY, REGION_KEY)` — the two most common filter combinations — which enables Snowflake to perform aggressive micro-partition pruning and reduces the data scanned per query.

The MERGE INTO pattern used for incremental loads avoids full table truncation and reload, keeping the ETL window short and reducing Snowflake credit consumption.

### Power BI Semantic Model

Power BI's **Auto date/time** feature is disabled. Using the explicit `DIM_DATE` table prevents Power BI from creating hidden date hierarchies for every date column, which bloats the model and slows performance.

All relationships are set to **single-direction** filter flow. Bidirectional cross-filtering is avoided on the fact tables because it can cause ambiguous filter contexts and degrade query performance significantly.

Heavy time-intelligence calculations (YTD, running totals) use `CALCULATE` with `REMOVEFILTERS` patterns rather than `ALL(table)` to avoid unintentionally clearing unrelated slicers.

The **Import** storage mode is recommended for datasets up to 100 million rows. For larger volumes or near-real-time requirements, configure **DirectQuery** against the Snowflake KPI views, which are already optimised for this access pattern.

---

## 10. Setup & Deployment

### Prerequisites

- Snowflake account with `ANALYTICS_DW` database and `GOLD` schema created
- Power BI Desktop (latest version)
- Snowflake ODBC driver or the native Power BI Snowflake connector
- Access credentials with `SELECT` on all Gold layer tables and views

### Step 1 — Create the schema

Run `schema_ddl.sql` in a Snowflake worksheet with a role that has `CREATE TABLE` privileges on `ANALYTICS_DW.GOLD`.

### Step 2 — Load reference data

Upload the CSV files using the Snowflake web UI (Data → Load Data) or via Snowpipe / COPY INTO commands:

```sql
COPY INTO ANALYTICS_DW.GOLD.DIM_REGION
FROM @your_stage/dim_region.csv
FILE_FORMAT = (TYPE = CSV FIELD_OPTIONALLY_ENCLOSED_BY = '"' SKIP_HEADER = 1);
```

Repeat for each CSV in this order: `dim_region` → `dim_customer` → `dim_product` → `dim_employee` → `dim_date` → `fact_sales` → `fact_operations`.

### Step 3 — Run transformations

Execute `transformations.sql` sections in order: Section 1 (date dimension), Section 2 (staging views), Section 3 (upserts), Section 4 (KPI views). Schedule Section 3 and 4 to run on your desired refresh cadence (e.g. daily at 06:00 UTC).

### Step 4 — Connect Power BI

Open Power BI Desktop → Get Data → Snowflake. Enter your account URL and credentials. Import the Gold tables and KPI views. Verify all relationships are correctly inferred or set them manually as described in Section 4.

### Step 5 — Import DAX Measures

Create a new blank table named `_Measures`. Open `dax_measures.md` and paste each measure block into **Modeling → New Measure**. Organise measures into display folders.

### Step 6 — Build Dashboards

Follow the layout guide in Section 7. Publish to Power BI Service and configure a scheduled refresh to match your Snowflake ETL cadence.

---

## 11. File Index

| File | Description |
|---|---|
| `schema_ddl.sql` | Snowflake Gold layer DDL — all CREATE TABLE statements with constraints and clustering keys |
| `transformations.sql` | ETL SQL — date spine, staging views, Gold upserts, KPI pre-aggregation views, analytical query examples |
| `dax_measures.md` | Complete DAX measures reference with copy-paste code blocks and model settings guide |
| `dim_date.csv` | 731 rows covering 2024-01-01 to 2025-12-31 |
| `dim_customer.csv` | 100 mock customers across segments, regions, and tiers |
| `dim_product.csv` | 40 products across Software, Hardware, Services, and Cloud categories |
| `dim_region.csv` | 8 geographic regions across 6 continents |
| `dim_employee.csv` | 30 employees across Sales, Ops, Support, CS, and Pre-Sales |
| `fact_sales.csv` | ~1,240 order line items from 500 orders (2024–2025) |
| `fact_operations.csv` | 400 operational activities with SLA, CSAT, and cost data |
| `README.md` | This document |
