# DAX Measures — Power BI Analytics Dashboard

> **How to use:** In Power BI Desktop, go to **Modeling → New Measure** and paste each
> measure block into the formula bar. Organise them into a dedicated **_Measures** table
> (hidden from report view) for a clean model.

---

## 1. Revenue Measures

### Total Gross Revenue
```dax
Total Gross Revenue =
SUM ( FACT_SALES[GROSS_REVENUE] )
```

### Total Net Revenue
```dax
Total Net Revenue =
SUM ( FACT_SALES[NET_REVENUE] )
```

### Total Discount Amount
```dax
Total Discounts =
SUM ( FACT_SALES[DISCOUNT_AMOUNT] )
```

### Discount Rate
```dax
Discount Rate =
DIVIDE (
    [Total Discounts],
    [Total Gross Revenue],
    0
)
```
*Format as %.*

### Average Order Value (AOV)
```dax
Avg Order Value =
DIVIDE (
    [Total Net Revenue],
    DISTINCTCOUNT ( FACT_SALES[ORDER_ID] ),
    0
)
```

### Revenue per Unit
```dax
Revenue per Unit =
DIVIDE (
    [Total Net Revenue],
    SUM ( FACT_SALES[QUANTITY] ),
    0
)
```

---

## 2. Profitability Measures

### Total COGS
```dax
Total COGS =
SUM ( FACT_SALES[COGS] )
```

### Gross Profit
```dax
Gross Profit =
SUM ( FACT_SALES[GROSS_PROFIT] )
```

### Gross Margin %
```dax
Gross Margin % =
DIVIDE (
    [Gross Profit],
    [Total Net Revenue],
    0
)
```
*Format as %.*

### Net Profit (after operational costs)
```dax
Net Profit =
[Gross Profit] - [Total Operational Cost]
```

### Net Margin %
```dax
Net Margin % =
DIVIDE (
    [Net Profit],
    [Total Net Revenue],
    0
)
```

---

## 3. Time Intelligence — Period Comparisons

> These measures require a properly marked **Date Table** in Power BI.
> Mark `DIM_DATE[FULL_DATE]` as the date table.

### Year-to-Date (YTD) Revenue
```dax
YTD Revenue =
TOTALYTD (
    [Total Net Revenue],
    DIM_DATE[FULL_DATE]
)
```

### Prior Year Revenue
```dax
PY Revenue =
CALCULATE (
    [Total Net Revenue],
    SAMEPERIODLASTYEAR ( DIM_DATE[FULL_DATE] )
)
```

### Year-over-Year Growth
```dax
YoY Revenue Growth =
DIVIDE (
    [Total Net Revenue] - [PY Revenue],
    [PY Revenue],
    0
)
```
*Format as %.*

### YTD — Prior Year
```dax
PY YTD Revenue =
TOTALYTD (
    [Total Net Revenue],
    SAMEPERIODLASTYEAR ( DIM_DATE[FULL_DATE] )
)
```

### YTD Growth vs Prior Year
```dax
YTD vs PY Growth =
DIVIDE (
    [YTD Revenue] - [PY YTD Revenue],
    [PY YTD Revenue],
    0
)
```

### Month-to-Date Revenue
```dax
MTD Revenue =
TOTALMTD (
    [Total Net Revenue],
    DIM_DATE[FULL_DATE]
)
```

### Prior Month Revenue
```dax
PM Revenue =
CALCULATE (
    [Total Net Revenue],
    DATEADD ( DIM_DATE[FULL_DATE], -1, MONTH )
)
```

### Month-over-Month Growth
```dax
MoM Revenue Growth =
DIVIDE (
    [Total Net Revenue] - [PM Revenue],
    [PM Revenue],
    0
)
```

### Running Total Revenue
```dax
Running Total Revenue =
CALCULATE (
    [Total Net Revenue],
    FILTER (
        ALL ( DIM_DATE[FULL_DATE] ),
        DIM_DATE[FULL_DATE] <= MAX ( DIM_DATE[FULL_DATE] )
    )
)
```

### Quarter-to-Date Revenue
```dax
QTD Revenue =
TOTALQTD (
    [Total Net Revenue],
    DIM_DATE[FULL_DATE]
)
```

---

## 4. Volume & Order Measures

### Total Orders
```dax
Total Orders =
DISTINCTCOUNT ( FACT_SALES[ORDER_ID] )
```

### Total Units Sold
```dax
Total Units Sold =
SUM ( FACT_SALES[QUANTITY] )
```

### Total Customers (with sales)
```dax
Active Customers =
DISTINCTCOUNT ( FACT_SALES[CUSTOMER_KEY] )
```

### New Customers (first order in period)
```dax
New Customers =
VAR _MinDate = MIN ( DIM_DATE[FULL_DATE] )
VAR _MaxDate = MAX ( DIM_DATE[FULL_DATE] )
RETURN
COUNTROWS (
    FILTER (
        VALUES ( FACT_SALES[CUSTOMER_KEY] ),
        CALCULATE (
            MIN ( DIM_DATE[FULL_DATE] ),
            REMOVEFILTERS ( DIM_DATE )
        ) >= _MinDate &&
        CALCULATE (
            MIN ( DIM_DATE[FULL_DATE] ),
            REMOVEFILTERS ( DIM_DATE )
        ) <= _MaxDate
    )
)
```

### Return Rate
```dax
Return Rate =
DIVIDE (
    CALCULATE (
        DISTINCTCOUNT ( FACT_SALES[ORDER_ID] ),
        FACT_SALES[ORDER_STATUS] = "Returned"
    ),
    [Total Orders],
    0
)
```

---

## 5. Operational KPI Measures

### Total Operations
```dax
Total Operations =
COUNTROWS ( FACT_OPERATIONS )
```

### SLA Met Count
```dax
SLA Met Count =
CALCULATE (
    COUNTROWS ( FACT_OPERATIONS ),
    FACT_OPERATIONS[SLA_MET] = TRUE()
)
```

### SLA Compliance Rate
```dax
SLA Compliance % =
DIVIDE (
    [SLA Met Count],
    [Total Operations],
    0
)
```
*Format as %. Target: ≥ 90%.*

### SLA Breached Count
```dax
SLA Breached =
CALCULATE (
    COUNTROWS ( FACT_OPERATIONS ),
    FACT_OPERATIONS[SLA_MET] = FALSE()
)
```

### Average Resolution Time (hours)
```dax
Avg Resolution Time (hrs) =
AVERAGE ( FACT_OPERATIONS[RESOLUTION_TIME_HRS] )
```

### Average CSAT Score
```dax
Avg CSAT Score =
AVERAGEX (
    FILTER (
        FACT_OPERATIONS,
        NOT ISBLANK ( FACT_OPERATIONS[SATISFACTION_SCORE] )
    ),
    FACT_OPERATIONS[SATISFACTION_SCORE]
)
```

### Total Operational Cost
```dax
Total Operational Cost =
SUM ( FACT_OPERATIONS[COST_OF_OPERATION] )
```

### Cost per Operation
```dax
Cost per Operation =
DIVIDE (
    [Total Operational Cost],
    [Total Operations],
    0
)
```

### Critical Ticket Volume
```dax
Critical Tickets =
CALCULATE (
    COUNTROWS ( FACT_OPERATIONS ),
    FACT_OPERATIONS[PRIORITY] = "Critical"
)
```

---

## 6. Customer KPI Measures

### Customer Lifetime Value (avg)
```dax
Avg Customer LTV =
AVERAGE ( DIM_CUSTOMER[LIFETIME_VALUE] )
```

### Revenue per Customer
```dax
Revenue per Customer =
DIVIDE (
    [Total Net Revenue],
    [Active Customers],
    0
)
```

### Gold-Tier Customer Revenue Share
```dax
Gold Tier Revenue % =
DIVIDE (
    CALCULATE (
        [Total Net Revenue],
        DIM_CUSTOMER[CUSTOMER_TIER] = "Gold"
    ),
    [Total Net Revenue],
    0
)
```

---

## 7. Product KPI Measures

### Top Product Revenue
```dax
Top Product Revenue =
MAXX (
    VALUES ( DIM_PRODUCT[PRODUCT_NAME] ),
    [Total Net Revenue]
)
```

### Product Margin %
```dax
Product Margin % =
DIVIDE (
    [Gross Profit],
    [Total Net Revenue],
    0
)
```

### Units Returned
```dax
Units Returned =
CALCULATE (
    SUM ( FACT_SALES[QUANTITY] ),
    FACT_SALES[ORDER_STATUS] = "Returned"
)
```

---

## 8. KPI Card Helper Measures

### Revenue vs Target (dynamic)
> Assumes a `KPI_TARGETS` table with columns `[METRIC]` and `[TARGET_VALUE]`.

```dax
Revenue Target =
LOOKUPVALUE (
    KPI_TARGETS[TARGET_VALUE],
    KPI_TARGETS[METRIC], "Net Revenue"
)
```

```dax
Revenue vs Target % =
DIVIDE (
    [Total Net Revenue],
    [Revenue Target],
    0
)
```

### Variance to Target (label)
```dax
Revenue Variance Label =
VAR _pct = [Revenue vs Target %]
RETURN
IF (
    _pct >= 1,
    "✅ " & FORMAT ( _pct - 1, "0.0%" ) & " above target",
    "⚠️ " & FORMAT ( 1 - _pct, "0.0%" ) & " below target"
)
```

---

## 9. Formatting & UX Helpers

### Selected Period Label
```dax
Selected Period =
IF (
    HASONEVALUE ( DIM_DATE[YEAR_MONTH] ),
    SELECTEDVALUE ( DIM_DATE[YEAR_MONTH] ),
    "Multiple Periods"
)
```

### Dynamic Measure Title
```dax
Chart Title =
"Net Revenue — " & [Selected Period]
```

### Blank Guard
> Use this pattern to avoid blank visuals when no data exists.
```dax
Net Revenue (safe) =
IF (
    ISBLANK ( [Total Net Revenue] ),
    0,
    [Total Net Revenue]
)
```

---

## 10. Recommended Power BI Model Settings

| Setting | Recommendation |
|---|---|
| Date table | Mark `DIM_DATE` as official date table on `FULL_DATE` column |
| Relationships | Single-direction (dim → fact) for all FK relationships |
| Cross-filter | Single direction; enable bidirectional only where needed for slicers |
| Storage mode | Import (for sub-100M row models); DirectQuery for live Snowflake |
| Row-level security | Define roles in Power BI Service per REGION or DEPARTMENT |
| Auto date/time | **Disable** (use DIM_DATE instead) |
