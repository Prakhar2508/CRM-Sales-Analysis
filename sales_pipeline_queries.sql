/* =====================================================================
   CRM SALES PIPELINE ANALYTICS - SQL QUERIES
   Database : Microsoft SQL Server (T-SQL)
   Tables   : accounts, products, sales_teams, sales_pipeline
   Purpose  : Basic SQL that reproduces the KPIs used in the Power BI report.
              Each query lists the result you should get, so you can check it.

   How to load the data:
     1. In SSMS, right-click the database > Tasks > Import Flat File.
     2. Import the 4 CSV files as tables named: accounts, products,
        sales_teams, sales_pipeline (keep every column as text for the
        date columns; they are in DD-MM-YYYY format).
   ===================================================================== */


/* ---------------------------------------------------------------------
   0. SETUP - CLEAN VIEW
   Fixes the two issues found while profiling the data:
     - Product name 'GTXPro' in the pipeline should be 'GTX Pro'
       (otherwise 1,480 rows will not match the products table).
     - Dates are stored as text (DD-MM-YYYY); convert them to real dates.
   All queries below use this view instead of the raw table.
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_sales_pipeline AS
SELECT
    opportunity_id,
    sales_agent,
    CASE WHEN product = 'GTXPro' THEN 'GTX Pro' ELSE product END AS product,
    NULLIF(account, '')                         AS account,
    deal_stage,
    TRY_CONVERT(date, NULLIF(engage_date, ''), 105) AS engage_date,   -- 105 = DD-MM-YYYY
    TRY_CONVERT(date, NULLIF(close_date,  ''), 105) AS close_date,    -- NULLIF stops blanks becoming 1900-01-01
    close_value
FROM dbo.sales_pipeline;
GO


/* =====================================================================
   A. DATA QUALITY CHECKS
   ===================================================================== */

-- A1. Row count of every table
-- Expected: accounts 85 | products 7 | sales_teams 35 | sales_pipeline 8,800
SELECT 'accounts' AS table_name, COUNT(*) AS row_count FROM dbo.accounts
UNION ALL
SELECT 'products',       COUNT(*) FROM dbo.products
UNION ALL
SELECT 'sales_teams',    COUNT(*) FROM dbo.sales_teams
UNION ALL
SELECT 'sales_pipeline', COUNT(*) FROM dbo.sales_pipeline;


-- A2. Products in the pipeline that do not match the products table (RAW table)
-- Expected: 'GTXPro' - 1,480 rows (this is the mismatch fixed in the view)
SELECT
    p.product      AS pipeline_product,
    COUNT(*)       AS rows_affected
FROM dbo.sales_pipeline AS p
LEFT JOIN dbo.products  AS pr ON pr.product = p.product
WHERE pr.product IS NULL
GROUP BY p.product;


-- A3. Missing values by deal stage
-- Expected: Engaging 1,589 rows (1,088 no account) | Prospecting 500 rows
--           (337 no account, all 500 no dates) | Won 4,238 and Lost 2,473 (nothing missing)
SELECT
    deal_stage,
    COUNT(*)                                                   AS total_rows,
    SUM(CASE WHEN account     IS NULL THEN 1 ELSE 0 END)       AS missing_account,
    SUM(CASE WHEN engage_date IS NULL THEN 1 ELSE 0 END)       AS missing_engage_date,
    SUM(CASE WHEN close_date  IS NULL THEN 1 ELSE 0 END)       AS missing_close_date
FROM dbo.vw_sales_pipeline
GROUP BY deal_stage
ORDER BY total_rows DESC;


-- A4. Lost deals always have a close value of 0 (the data never records lost value)
-- Expected: Lost - 2,473 deals, minimum 0, maximum 0
SELECT
    deal_stage,
    COUNT(*)         AS deals,
    MIN(close_value) AS min_value,
    MAX(close_value) AS max_value
FROM dbo.vw_sales_pipeline
WHERE deal_stage IN ('Won', 'Lost')
GROUP BY deal_stage;


/* =====================================================================
   B. HEADLINE KPIs
   ===================================================================== */

-- B1. Executive summary (same numbers as the KPI cards on Page 1)
-- Expected: total 8,800 | won 4,238 | lost 2,473 | open 2,089
--           won revenue 10,005,534 | win rate 63.15% | avg deal size 2,360.91
SELECT
    COUNT(*)                                                                  AS total_opportunities,
    SUM(CASE WHEN deal_stage = 'Won'  THEN 1 ELSE 0 END)                      AS won_opportunities,
    SUM(CASE WHEN deal_stage = 'Lost' THEN 1 ELSE 0 END)                      AS lost_opportunities,
    SUM(CASE WHEN deal_stage IN ('Engaging', 'Prospecting') THEN 1 ELSE 0 END) AS open_opportunities,
    SUM(CASE WHEN deal_stage = 'Won' THEN close_value ELSE 0 END)             AS won_revenue,
    CAST(100.0 * SUM(CASE WHEN deal_stage = 'Won' THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN deal_stage IN ('Won', 'Lost') THEN 1 ELSE 0 END), 0)
         AS DECIMAL(5, 2))                                                    AS win_rate_pct,
    CAST(SUM(CASE WHEN deal_stage = 'Won' THEN close_value END)
         / NULLIF(SUM(CASE WHEN deal_stage = 'Won' THEN 1 END), 0)
         AS DECIMAL(10, 2))                                                   AS avg_deal_size
FROM dbo.vw_sales_pipeline;


-- B2. Opportunities by deal stage (the snapshot funnel)
-- Expected: Won 4,238 | Lost 2,473 | Engaging 1,589 | Prospecting 500
SELECT
    deal_stage,
    COUNT(*) AS opportunities
FROM dbo.vw_sales_pipeline
GROUP BY deal_stage
ORDER BY opportunities DESC;


-- B3. Average sales cycle in days (engage date to close date)
-- Expected: Won about 51.8 days | Lost about 41.5 days (Lost deals close faster)
SELECT
    deal_stage,
    COUNT(*) AS closed_deals,
    CAST(AVG(CAST(DATEDIFF(DAY, engage_date, close_date) AS DECIMAL(10, 2))) AS DECIMAL(10, 1)) AS avg_cycle_days
FROM dbo.vw_sales_pipeline
WHERE deal_stage IN ('Won', 'Lost')
  AND engage_date IS NOT NULL
  AND close_date  IS NOT NULL
GROUP BY deal_stage;


/* =====================================================================
   C. TRENDS OVER TIME
   ===================================================================== */

-- C1. Monthly won revenue
-- Expected: Mar 2017 = 1,134,672 ... Dec 2017 = 1,131,573 (10 months, total 10,005,534)
SELECT
    YEAR(close_date)   AS yr,
    MONTH(close_date)  AS mth,
    COUNT(*)           AS won_deals,
    SUM(close_value)   AS won_revenue
FROM dbo.vw_sales_pipeline
WHERE deal_stage = 'Won'
GROUP BY YEAR(close_date), MONTH(close_date)
ORDER BY yr, mth;


-- C2. Month-over-month growth % (uses LAG to read the previous month)
-- Expected: Apr -36.4% | May +42.1% | Jun +30.5% | Jul -47.9% | Aug +50.7%
--           Sep +17.6% | Oct -40.7% | Nov +28.3% | Dec +20.5%  (Mar is blank)
WITH monthly AS (
    SELECT
        YEAR(close_date)  AS yr,
        MONTH(close_date) AS mth,
        SUM(close_value)  AS won_revenue
    FROM dbo.vw_sales_pipeline
    WHERE deal_stage = 'Won'
    GROUP BY YEAR(close_date), MONTH(close_date)
)
SELECT
    yr,
    mth,
    won_revenue,
    LAG(won_revenue) OVER (ORDER BY yr, mth)  AS previous_month_revenue,
    CAST(100.0 * (won_revenue - LAG(won_revenue) OVER (ORDER BY yr, mth))
         / NULLIF(LAG(won_revenue) OVER (ORDER BY yr, mth), 0) AS DECIMAL(6, 1)) AS mom_growth_pct
FROM monthly
ORDER BY yr, mth;


-- C3. Quarterly won revenue and quarter-over-quarter growth %
-- Expected: Q1 1,134,672 (March only) | Q2 3,086,111 | Q3 2,982,255 | Q4 2,802,496
--           QoQ: Q3 -3.4% | Q4 -6.0%  (Q2 +172% is only because Q1 has one month)
WITH quarterly AS (
    SELECT
        YEAR(close_date)                AS yr,
        DATEPART(QUARTER, close_date)   AS qtr,
        SUM(close_value)                AS won_revenue
    FROM dbo.vw_sales_pipeline
    WHERE deal_stage = 'Won'
    GROUP BY YEAR(close_date), DATEPART(QUARTER, close_date)
)
SELECT
    yr,
    qtr,
    won_revenue,
    CAST(100.0 * (won_revenue - LAG(won_revenue) OVER (ORDER BY yr, qtr))
         / NULLIF(LAG(won_revenue) OVER (ORDER BY yr, qtr), 0) AS DECIMAL(6, 1)) AS qoq_growth_pct
FROM quarterly
ORDER BY yr, qtr;


-- C4. Opportunities created per month (by engage date)
-- Expected: Oct 2016 = 7 ... Dec 2017 = 121 (15 months, total 8,300;
--           the other 500 Prospecting deals have no engage date)
SELECT
    YEAR(engage_date)   AS yr,
    MONTH(engage_date)  AS mth,
    COUNT(*)            AS opportunities_created
FROM dbo.vw_sales_pipeline
WHERE engage_date IS NOT NULL
GROUP BY YEAR(engage_date), MONTH(engage_date)
ORDER BY yr, mth;


/* =====================================================================
   D. PERFORMANCE BY PRODUCT, TEAM, CUSTOMER
   ===================================================================== */

-- D1. Product performance: revenue, win rate and average deal size
-- Expected (top rows): GTX Pro 3,510,578 (win rate 63.6%) | GTX Plus Pro 2,629,651 (64.3%)
--                      MG Advanced 2,216,387 (60.3%) ... GTK 500 avg deal size 26,707
SELECT
    pr.series,
    p.product,
    SUM(CASE WHEN p.deal_stage = 'Won' THEN p.close_value ELSE 0 END)             AS won_revenue,
    SUM(CASE WHEN p.deal_stage = 'Won'  THEN 1 ELSE 0 END)                        AS won_deals,
    SUM(CASE WHEN p.deal_stage = 'Lost' THEN 1 ELSE 0 END)                        AS lost_deals,
    CAST(100.0 * SUM(CASE WHEN p.deal_stage = 'Won' THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN p.deal_stage IN ('Won', 'Lost') THEN 1 ELSE 0 END), 0)
         AS DECIMAL(5, 1))                                                         AS win_rate_pct,
    CAST(AVG(CASE WHEN p.deal_stage = 'Won' THEN p.close_value END) AS DECIMAL(10, 0)) AS avg_deal_size
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.products          AS pr ON pr.product = p.product
GROUP BY pr.series, p.product
ORDER BY won_revenue DESC;


-- D2. Revenue by sales region and manager
-- Expected (one row per manager): Melvin Marxen (Central) 2,251,930 | Summer Sewald (West) 1,964,750
--           Rocco Neubert (East) 1,960,545 | Celia Rouche (West) 1,603,897 | Cara Losch (East) 1,130,049
--           Dustin Brinkmann (Central) 1,094,363
-- Region totals (add the two managers in each region): West 3.57M | Central 3.35M | East 3.09M
SELECT
    t.regional_office,
    t.manager,
    COUNT(*)                                                  AS total_opportunities,
    SUM(CASE WHEN p.deal_stage = 'Won' THEN p.close_value ELSE 0 END) AS won_revenue
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.sales_teams       AS t ON t.sales_agent = p.sales_agent
GROUP BY t.regional_office, t.manager
ORDER BY won_revenue DESC;


-- D3. Top 10 customers by won revenue
-- Expected: Kan-code 341,455 | Konex 269,245 | Condax 206,410 | Cheers 198,020 | Hottechi 194,957 ...
SELECT TOP (10)
    a.account,
    a.sector,
    a.office_location,
    SUM(p.close_value) AS won_revenue
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.accounts          AS a ON a.account = p.account
WHERE p.deal_stage = 'Won'
GROUP BY a.account, a.sector, a.office_location
ORDER BY won_revenue DESC;


-- D4. Revenue by sector, with each sector's share of total revenue
-- Expected: retail 1.87M (18.7%) | technolgy 1.52M (15.2%) | medical 1.36M (13.6%) ...
-- Note: the source data spells 'technolgy' (typo) and lower-cases sectors; fix it in Power Query.
SELECT
    a.sector,
    COUNT(DISTINCT a.account)  AS customers,
    SUM(p.close_value)         AS won_revenue,
    CAST(100.0 * SUM(p.close_value) / SUM(SUM(p.close_value)) OVER () AS DECIMAL(5, 2)) AS pct_of_total
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.accounts          AS a ON a.account = p.account
WHERE p.deal_stage = 'Won'
GROUP BY a.sector
ORDER BY won_revenue DESC;


-- D5. Revenue by customer country
-- Expected: United States 8.43M (84.2% of total); Korea is the largest international market (195K)
SELECT
    a.office_location AS country,
    COUNT(DISTINCT a.account) AS customers,
    SUM(p.close_value)        AS won_revenue,
    CAST(100.0 * SUM(p.close_value) / SUM(SUM(p.close_value)) OVER () AS DECIMAL(5, 1)) AS pct_of_total
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.accounts          AS a ON a.account = p.account
WHERE p.deal_stage = 'Won'
GROUP BY a.office_location
ORDER BY won_revenue DESC;


-- D6. Sales agent leaderboard: revenue, win rate and rank
-- Only agents with at least 50 closed deals are ranked, so a tiny sample cannot top the list.
-- Expected: rank 1 Darcel Schlecht 1,153,214 (63.1% win rate) | 2 Vicki Laflamme 478,396 | 3 Kary Hendrixson 454,298
WITH agent_stats AS (
    SELECT
        sales_agent,
        SUM(CASE WHEN deal_stage = 'Won'  THEN 1 ELSE 0 END)                   AS won_deals,
        SUM(CASE WHEN deal_stage IN ('Won', 'Lost') THEN 1 ELSE 0 END)         AS closed_deals,
        SUM(CASE WHEN deal_stage = 'Won' THEN close_value ELSE 0 END)          AS won_revenue
    FROM dbo.vw_sales_pipeline
    GROUP BY sales_agent
)
SELECT
    RANK() OVER (ORDER BY won_revenue DESC)                                    AS revenue_rank,
    sales_agent,
    won_revenue,
    closed_deals,
    CAST(100.0 * won_deals / NULLIF(closed_deals, 0) AS DECIMAL(5, 1))         AS win_rate_pct
FROM agent_stats
WHERE closed_deals >= 50
ORDER BY revenue_rank;


/* =====================================================================
   E. PIPELINE HEALTH
   ===================================================================== */

-- E1. Estimated open pipeline value by product
-- The data has no deal amount for open deals, so each open deal is valued at its
-- product's list price. This is an ESTIMATE, not actual pipeline value.
-- Expected: total 4,966,215 | GTX Pro about 1.61M | GTX Plus Pro 1.22M | MG Advanced 1.11M
SELECT
    p.product,
    COUNT(*)            AS open_deals,
    SUM(pr.sales_price) AS estimated_pipeline_value
FROM dbo.vw_sales_pipeline AS p
JOIN dbo.products          AS pr ON pr.product = p.product
WHERE p.deal_stage IN ('Engaging', 'Prospecting')
GROUP BY p.product
ORDER BY estimated_pipeline_value DESC;


-- E2. Stalled opportunities
-- An Engaging deal is "stalled" when it has been open longer than the average sales
-- cycle. "Today" is the last close date in the data (31 Dec 2017), because using the
-- real date would make every 2017 deal look about nine years old.
-- Expected: 1,556 stalled deals out of 1,589 Engaging deals (about 98%)
WITH as_of AS (
    SELECT MAX(close_date) AS as_of_date
    FROM dbo.vw_sales_pipeline
),
avg_cycle AS (
    SELECT AVG(CAST(DATEDIFF(DAY, engage_date, close_date) AS DECIMAL(10, 4))) AS avg_days
    FROM dbo.vw_sales_pipeline
    WHERE engage_date IS NOT NULL
      AND close_date  IS NOT NULL
)
SELECT
    COUNT(*) AS engaging_deals,
    SUM(CASE WHEN DATEDIFF(DAY, p.engage_date, a.as_of_date) > c.avg_days THEN 1 ELSE 0 END) AS stalled_deals
FROM dbo.vw_sales_pipeline AS p
CROSS JOIN as_of      AS a
CROSS JOIN avg_cycle  AS c
WHERE p.deal_stage = 'Engaging';
