# Retail Basket & Revenue Analytics

![SQL Server](https://img.shields.io/badge/SQL%20Server-CC2927?logo=microsoftsqlserver&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-F2C811?logo=powerbi&logoColor=black)
![PBIR / TMDL](https://img.shields.io/badge/PBIR%20%2F%20TMDL-0F172A?color=0F172A)
![DAX](https://img.shields.io/badge/DAX-16A34A)
![Star Schema](https://img.shields.io/badge/Star%20Schema-334155)

End-to-end retail analytics on the Instacart market-basket extract: a SQL Server star schema, a Power BI Project (PBIR / TMDL) semantic model, and a three-page dashboard for basket mix, assortment, and year-over-year revenue.

## Executive summary

Grocery teams can see what sells and still miss why a basket repeats. This project answers three operating questions from one model:

- Which departments bring customers back, and which are discovered late in the cart?
- How does basket size and reorder rate move against the store baseline?
- How does revenue compare with the same period last year once every order has a stable calendar date?

The source file has no prices and no order dates. `sql/01_dw_star_schema.sql` adds both with deterministic rules, so a refresh reproduces the same revenue and the same year-over-year result.

| Grain | Rows |
| --- | ---: |
| Orders (`dw.Fact_Orders`) | 3,421,083 |
| Order lines (`dw.Fact_Order_Products`) | 33,819,106 |
| Customers (`dw.Dim_Users`) | 206,209 |
| Products (`dw.Dim_Products`) | 49,688 |

## Dashboard preview

The report is three 1280×720 pages. Export each page to PNG and save it under `assets/` with the filename in the tag. The working copy of this project did not include those exports, so the images render after the files are added.

![Executive Overview: orders, units, basket size, reorder rate, loyalty, and the store baseline](assets/01-executive-overview.png)

*Executive Overview. Core basket KPIs, department reorder rate, orders by day and hour, and loyalty tier.*

![Revenue and year-over-year performance by month, aisle, and department](assets/02-revenue-yoy.png)

*Revenue & YoY Performance. Revenue against last year, with the green or red YoY arrow bound to conditional formatting.*

![Assortment affinity and customer retention by aisle and loyalty tier](assets/03-assortment-retention.png)

*Assortment & Customer Retention. Aisle reorder against cart position, plus first-order versus repeat basket size by loyalty tier.*

| Page | What it shows |
| --- | --- |
| Executive Overview | Total Orders, Total Units Sold, Avg Basket Size, Reorder Rate % (arrow colored by `Reorder Status Color`), Active Customers, department slicers, and a day/hour order heatmap. |
| Revenue & YoY Performance | Total Revenue with `Revenue YoY Arrow`, Revenue LY, Orders YoY %, Avg Order Value, monthly revenue versus last year, aisles by revenue, and a department matrix. |
| Assortment & Customer Retention | Aisle scatter of units, reorder rate, and average cart position, plus first-order versus repeat basket size by Loyalty Tier. |

## Repository layout

```text
Retail_Dashboard/
├── Retail.pbip                  # Open this in Power BI Desktop
├── Retail.SemanticModel/        # TMDL semantic model
├── Retail.Report/               # PBIR report definition
├── sql/
│   ├── 00_staging_tables.sql    # dbo landing tables
│   └── 01_dw_star_schema.sql    # dw views, prices, and calendar
├── assets/                      # Page screenshots (*.png)
├── theme.json                   # Retail Corporate theme
└── README.md
```

Power BI local cache and the security binding file are gitignored (`**/.pbi/cache.abf`, `**/.pbi/localSettings.json`), as are `*.pbix` and `*.csv`.

## Data architecture

The semantic model imports six views from the `dw` schema. `Fact_Order_Products` is one row per product in an order (prior and train baskets unioned). `Fact_Orders` is one row per order. Each line inherits customer, date, and time of day through the order.

```mermaid
erDiagram
    Dim_Users ||--o{ Fact_Orders : "user_id"
    Dim_Date ||--o{ Fact_Orders : "order_date"
    Dim_Order_Time ||--o{ Fact_Orders : "time_key"
    Fact_Orders ||--o{ Fact_Order_Products : "order_id"
    Dim_Products ||--o{ Fact_Order_Products : "product_id"

    Dim_Users {
        int user_id PK
        int total_orders
        float avg_days_between_orders
    }
    Dim_Date {
        date order_date PK
        int calendar_year
        int month_num
        string month_name
        string quarter_name
    }
    Dim_Order_Time {
        int time_key PK
        int order_dow
        string day_name
        int order_hour_of_day
        string daypart
    }
    Dim_Products {
        int product_id PK
        string department
        string aisle
        decimal unit_price
    }
    Fact_Orders {
        int order_id PK
        int user_id FK
        int time_key FK
        date order_date FK
        int order_number
        float days_since_prior_order
    }
    Fact_Order_Products {
        int order_id FK
        int product_id FK
        int add_to_cart_order
        int reordered
    }
```

### Pricing

`unit_price` is a department list price plus a stable product offset:

```text
list price(department_id) + (product_id % 10) * 0.25
```

List prices run from $2.99 for produce to $14.99 for alcohol. Other departments use $4.99. Across 49,688 products the result spans $2.99 to $17.24. Revenue in DAX is the sum of that price across order lines. It is a reproducible commercial overlay, not a price from the source file.

### Calendar spine

`dw.Dim_Date` is 730 days beginning 2025-01-01, with year, month, and quarter. `dw.Fact_Orders.order_date` is rebuilt per customer:

1. Sum `days_since_prior_order` in `order_number` sequence. The first order contributes 0.
2. Start that customer at 2025-01-01 minus `(user_id % 365)` days.
3. Add the running day count.

The same `user_id` and order sequence always produce the same date, which is what `SAMEPERIODLASTYEAR` needs.

Because of the user offset, the rebuilt orders are not all inside the spine:

| Year | Orders | On `Dim_Date` |
| --- | ---: | --- |
| 2024 | 2,249,054 | No. These dates are before 2025-01-01. |
| 2025 | 1,172,020 | Yes. |
| 2026 | 9 | Yes, where the date is inside the 730-day spine. |

Year-over-year visuals resolve for 2025 dates that have a matching prior-year row on `Dim_Date`. Orders dated in 2024 remain on `Fact_Orders` and still drive basket and reorder metrics. They do not participate in the date relationship.

`Dim_Order_Time` is separate from the calendar. `time_key = order_dow * 100 + order_hour_of_day` (168 day/hour slots), with Sunday–Saturday names and Morning / Afternoon / Evening / Night.

## Key DAX metrics

All measures live in `_Measures`. `Loyalty Tier` is a calculated column on `dw Dim_Users`.

| Measure | Business definition |
| --- | --- |
| Total Orders | Distinct orders in the current filter. |
| Total Units Sold | Order lines. The source stores one row per unit. |
| Avg Basket Size | Units divided by orders. Returns 0 when there are no orders. |
| Reorder Rate % | Share of units with `reordered = 1`. |
| Active Customers | Distinct customers with an order in context. |
| Avg Days Between Orders | Average `days_since_prior_order`. The first order is blank and drops out of the average. |
| Avg Cart Position | Average `add_to_cart_order`. A lower number was added earlier. |
| Total Revenue | Sum of `unit_price` across the lines in context. |
| Avg Order Value | Revenue divided by orders. |
| Revenue LY / Orders LY | Same measure shifted with `SAMEPERIODLASTYEAR` on `dw Dim_Date[order_date]`. |
| Revenue YoY % / Orders YoY % | Change versus last year. Returns 0 when last year is blank or zero. |
| Reorder Variance | Reorder rate minus the store baseline, in percentage points. The baseline removes product and day/hour filters. |
| Basket Size Variance | Average basket size minus that same style of baseline, in units. |
| First-Order / Repeat-Order Basket Size | Basket size where `order_number = 1`, and where `order_number > 1`. |

KPI status labels are text measures meant for a card reference label:

- `▲ +2.3% vs Store Avg` when reorder variance is zero or positive
- `▼ -1.4% vs Store Avg` when it is negative
- `▲ +4.2% YoY` / `▼ -3.1% YoY` for revenue

The matching color measures return `#16A34A` when the variance is zero or better and `#DC2626` when it is negative. Bind the color measure in conditional formatting with format style **Field value**.

`Loyalty Tier` bands lifetime `total_orders`:

| Tier | Rule | Customers |
| --- | --- | ---: |
| 1. Occasional (1-4) | Under 5 orders | 23,986 |
| 2. Regular (5-19) | 5 to 19 orders | 128,292 |
| 3. VIP Loyalist (20+) | 20 or more orders | 53,931 |

The numeric prefix keeps the tiers in that order when the column is sorted A to Z.

## Insights and recommendations

Figures below are store-level, calculated from `dw.Fact_Order_Products` joined to `dw.Dim_Products`.

**Staples carry the repeat purchase.** Dairy eggs reorder on 67.0% of units (cart position 7.51, 5.63 million units). Beverages reorder on 65.4% and are added earlier (cart position 6.98). Produce reorders on 65.1% and is the volume department at 9.89 million units. These three are the replenishment engine. Availability and reorder prompts belong here before they belong anywhere else.

**Late cart position plus a weak reorder rate is a discovery aisle, not a traffic driver.** Pantry reorders on 34.7% of units at cart position 9.62. International reorders on 37.0% at cart position 9.97. Dry goods pasta is later still (cart position 10.24) with a 46.2% reorder rate. Use these aisles for attachment and assortment tests. Do not score them as if they should match dairy or produce on repeat rate.

**Early cart position is destination behavior.** Alcohol is the earliest department in the cart (position 5.44) with a 57.1% reorder rate. It is not a late-basket impulse aisle. Babies is the latest (position 10.60) but still reorders on 57.8% of units, so a late position alone does not mean a one-time purchase.

**Retention spend should start with the VIP band.** 53,931 customers have 20 or more orders. Regulars are the majority (128,292). Occasionals are the smallest band (23,986). First-order versus repeat basket size, split by this tier, is on the Assortment page so a larger repeat basket can be checked before a loyalty offer is funded.

## How to reproduce

1. Create a SQL Server database named `Retail`.
2. Run `sql/00_staging_tables.sql`.
3. Load the six Instacart CSVs into the `dbo` tables. Keep the files out of git. `days_since_prior_order` must stay nullable. The first order for a customer is blank.
4. Run `sql/01_dw_star_schema.sql`.
5. Install Power BI Desktop with Power BI Project (PBIP) support.
6. Open `Retail.pbip`.
7. In each TMDL partition under `Retail.SemanticModel/definition/tables/`, point `Sql.Database` at your instance. The checked-in model uses `DESKTOP-C8G2FJO`.
8. Refresh the model. Import `theme.json` from **View > Themes > Browse for themes** if you want the Retail Corporate palette on top of the report theme.

The report pages are Executive Overview, Revenue & YoY Performance, and Assortment & Customer Retention.

## Stack

- SQL Server views in schema `dw`
- Power BI Project: `Retail.pbip`, PBIR report JSON, TMDL semantic model
- DAX measures in `_Measures`, including `SAMEPERIODLASTYEAR` on `dw Dim_Date`
- Star schema relationships: dimensions filter `Fact_Orders`, and the order filters `Fact_Order_Products`
