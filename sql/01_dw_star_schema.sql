/*
    dw star schema for the Retail Power BI model.

    Views only. The dbo staging tables stay untouched.

    Two deterministic overlays make revenue and year-over-year analysis
    possible on a source file that has neither prices nor order dates:

    unit_price
        Department list price + (product_id % 10) * 0.25.
        The same product always receives the same price.

    order_date
        For each customer, walk order_number and add days_since_prior_order.
        Anchor that running total to 2025-01-01, then shift the whole
        customer timeline back by (user_id % 365) days.
        The same order always lands on the same date.

    Dim_Date is a 730-day spine that starts on 2025-01-01.
    Customer offsets pull many reconstructed orders into 2024, before that
    spine starts. Those orders still exist on Fact_Orders. They do not
    match Dim_Date, so SAMEPERIODLASTYEAR only covers dates on the spine.
*/

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'dw')
    EXEC(N'CREATE SCHEMA dw');
GO

CREATE OR ALTER VIEW dw.Dim_Date
AS
WITH Tally AS (
    SELECT TOP (730)
        ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
    FROM sys.all_objects AS a
    CROSS JOIN sys.all_objects AS b
)
SELECT
    DATEADD(DAY, n, CAST('2025-01-01' AS date)) AS order_date,
    YEAR(DATEADD(DAY, n, CAST('2025-01-01' AS date))) AS calendar_year,
    MONTH(DATEADD(DAY, n, CAST('2025-01-01' AS date))) AS month_num,
    DATENAME(MONTH, DATEADD(DAY, n, CAST('2025-01-01' AS date))) AS month_name,
    'Q' + CAST(DATEPART(QUARTER, DATEADD(DAY, n, CAST('2025-01-01' AS date))) AS varchar(1)) AS quarter_name
FROM Tally;
GO

CREATE OR ALTER VIEW dw.Dim_Order_Time
AS
SELECT DISTINCT
    (CAST(order_dow AS int) * 100) + CAST(order_hour_of_day AS int) AS time_key,
    order_dow,
    CASE order_dow
        WHEN 0 THEN 'Sunday'
        WHEN 1 THEN 'Monday'
        WHEN 2 THEN 'Tuesday'
        WHEN 3 THEN 'Wednesday'
        WHEN 4 THEN 'Thursday'
        WHEN 5 THEN 'Friday'
        WHEN 6 THEN 'Saturday'
    END AS day_name,
    order_hour_of_day,
    CASE
        WHEN order_hour_of_day BETWEEN 6 AND 11 THEN 'Morning'
        WHEN order_hour_of_day BETWEEN 12 AND 16 THEN 'Afternoon'
        WHEN order_hour_of_day BETWEEN 17 AND 21 THEN 'Evening'
        ELSE 'Night'
    END AS daypart
FROM dbo.orders;
GO

CREATE OR ALTER VIEW dw.Dim_Products
AS
SELECT
    p.product_id,
    p.product_name,
    p.aisle_id,
    a.aisle,
    p.department_id,
    d.department,
    CAST(
        CASE p.department_id
            WHEN 1 THEN 5.49   -- frozen
            WHEN 3 THEN 4.29   -- bakery
            WHEN 4 THEN 2.99   -- produce
            WHEN 5 THEN 14.99  -- alcohol
            WHEN 7 THEN 3.79   -- beverages
            WHEN 12 THEN 11.49 -- meat seafood
            WHEN 16 THEN 4.49  -- dairy eggs
            WHEN 19 THEN 3.59  -- snacks
            ELSE 4.99
        END + ((p.product_id % 10) * 0.25) AS decimal(10, 2)
    ) AS unit_price
FROM dbo.products AS p
LEFT JOIN dbo.aisles AS a
    ON p.aisle_id = a.aisle_id
LEFT JOIN dbo.departments AS d
    ON p.department_id = d.department_id;
GO

CREATE OR ALTER VIEW dw.Dim_Users
AS
SELECT
    user_id,
    MAX(order_number) AS total_orders,
    ROUND(AVG(days_since_prior_order), 1) AS avg_days_between_orders
FROM dbo.orders
GROUP BY user_id;
GO

CREATE OR ALTER VIEW dw.Fact_Order_Products
AS
SELECT
    order_id,
    product_id,
    add_to_cart_order,
    reordered,
    'prior' AS eval_set
FROM dbo.order_products__prior
UNION ALL
SELECT
    order_id,
    product_id,
    add_to_cart_order,
    reordered,
    'train' AS eval_set
FROM dbo.order_products__train;
GO

CREATE OR ALTER VIEW dw.Fact_Orders
AS
WITH UserTimeline AS (
    SELECT
        order_id,
        user_id,
        order_number,
        order_dow,
        order_hour_of_day,
        days_since_prior_order,
        eval_set,
        SUM(ISNULL(CAST(days_since_prior_order AS int), 0)) OVER (
            PARTITION BY user_id
            ORDER BY order_number
            ROWS UNBOUNDED PRECEDING
        ) AS cumulative_days
    FROM dbo.orders
)
SELECT
    order_id,
    user_id,
    (CAST(order_dow AS int) * 100) + CAST(order_hour_of_day AS int) AS time_key,
    DATEADD(
        DAY,
        cumulative_days,
        DATEADD(DAY, -(user_id % 365), CAST('2025-01-01' AS date))
    ) AS order_date,
    order_number,
    days_since_prior_order,
    eval_set
FROM UserTimeline;
GO
