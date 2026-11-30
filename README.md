# CRM-Sales-Analysis
Power BI, DAX, Star Schema, Power Query, ETL, T-SQL, Excel

An interactive Power BI report that shows how a sales organization is performing: how healthy the pipeline is, where deals are won or lost, and which salespeople, customers and products drive revenue.

**[View the full report as a PDF](pdf/Sales%20Analytics%20Report.pdf)**

**Built with:** Power BI Desktop · DAX · Power Query · Star Schema Modeling · SQL Server (T-SQL)

---

## Business Problem

Sales leaders need quick answers to a few questions:

- Are we performing well, and is revenue going up or down?
- How healthy is the pipeline?
- Where are we winning and losing?
- Which salespeople, customers and products need attention?

The raw CRM data is spread across four tables and has data quality issues, so it cannot answer these questions as it is. This project cleans the data, models it, and turns it into a report a manager can read in under a minute.

## Dataset

| Table | Rows | What it holds |
|---|---|---|
| `sales_pipeline` | 8,800 | One row per sales opportunity: agent, product, account, stage, dates, value |
| `accounts` | 85 | Customer companies: sector, country, parent company |
| `products` | 7 | Products, product series, list price |
| `sales_teams` | 35 | Sales agents, their manager and regional office |

Opportunities move through four stages: **Prospecting → Engaging → Won / Lost**.
Data covers opportunities created from Oct 2016 and deals closed from Mar to Dec 2017.

Dataset source: *[add the link to where you downloaded the data]*

## Data Preparation

Checked with Power Query and SQL before building anything:

- **Fixed a product name mismatch.** `GTXPro` in the pipeline did not match `GTX Pro` in the products table. Left unfixed, it would have broken **1,480 rows (17%)** in every product chart.
- Corrected typos in sector and country names (`technolgy`, `Philipines`) and capitalized sector names.
- Converted the date columns from text (DD-MM-YYYY) to real dates.
- Checked for missing values and duplicates. Blank accounts appear only on open deals, so revenue and customer figures are not affected.
- Built a **Date table** so month, quarter and growth calculations work correctly.

## Data Model

A **star schema**: one fact table in the middle, with small lookup tables around it.

```mermaid
erDiagram
    ACCOUNTS    ||--o{ SALES_PIPELINE : "account"
    PRODUCTS    ||--o{ SALES_PIPELINE : "product"
    SALES_TEAMS ||--o{ SALES_PIPELINE : "sales_agent"
    DIM_DATE    ||--o{ SALES_PIPELINE : "close_date (active)"
    DIM_DATE    ||--o{ SALES_PIPELINE : "engage_date (inactive)"
```

The Date table has two relationships to the pipeline. `close_date` is the main one (used for revenue), and `engage_date` is switched on with `USERELATIONSHIP` when counting opportunities created.

## Key Measures

| Measure | What it shows |
|---|---|
| Won Revenue | Total value of won deals |
| Win Rate | Won deals ÷ closed deals (won + lost) |
| Average Deal Size | Won revenue ÷ won deals |
| Average Sales Cycle | Days from engage date to close date |
| MoM Growth % / QoQ Growth % | Change vs. the previous month / quarter |
| Estimated Open Pipeline Value | Open deals valued at product list price |
| Stalled Opportunities | Open Engaging deals older than the average sales cycle |

See **[docs/dax_measures.md](docs/dax_measures.md)** for every formula, with plain-English explanations and the expected values.

## Report Pages

| Page | Question it answers |
|---|---|
| **Executive Overview** | Are we performing well? Is revenue improving? |
| **Sales & Revenue Performance** | Which months and quarters were strongest? |
| **Pipeline & Funnel Analysis** | How healthy is the pipeline, and what is stuck? |
| **Sales Team Performance** | Who is winning, and who is struggling? |
| **Customer & Account Analysis** | Which customers, industries and countries drive revenue? |
| **Product Analysis** | Which products sell, win and earn the most? |
| **Salesperson Details** *(drill-through)* | Full picture for one salesperson |
| **Customer Details** *(drill-through)* | Full picture for one customer |

Every page has slicers and a reset button, and pages 2 to 6 have navigation buttons. Colors follow one rule across the report: teal = won, red = lost, amber = open or caution, blue/navy = totals.

## Key Insights

- **Revenue totals $10.0M** from 4,238 won deals, with a **63% win rate**. Average deal size is about $2,361.
- **Revenue spikes at the end of every quarter** (Mar, Jun, Sep, Dec) and drops in the first month after. Month-over-month swings of ±40% are normal here, so quarterly numbers are more reliable.
- **Revenue is slightly declining:** Q2 $3.09M → Q3 $2.98M (-3.4%) → Q4 $2.80M (-6.0%).
- **Win rate is steady at 60–65% across products and sectors**, so the difference between agents (55% to 70%) is not explained by what they sell.
- **Lost deals close faster than won deals** (about 41 days vs. 52 days).
- **Pipeline hygiene is a concern:** 1,556 of 1,589 open Engaging deals (98%) are older than the 48-day average sales cycle.
- **84% of revenue comes from the US.** International revenue is spread thinly across 14 countries.
- **Low customer dependence:** the top 10 customers make up only about 21% of revenue.
- **GTX products bring in 73% of revenue** ($7.3M).

### Suggested actions

1. Review the oldest open Engaging deals and decide to push or close each one.
2. Treat quarter-end spikes as a forecasting risk and track pipeline earlier in each quarter.
3. Look at growth outside the US to reduce reliance on one market.

## Limitations

The data has no sales targets, and lost or open deals have no real value. Because of that:

- **Target achievement** cannot be calculated.
- **Open pipeline value is an estimate** (list price), clearly labeled in the report.
- **Year-over-year growth** is not shown, because all closed deals are in 2017.
- **The funnel is a snapshot** of each deal's current stage, not a timed conversion funnel, because there is no stage history.

## SQL

[sql/sales_pipeline_queries.sql](sql/sales_pipeline_queries.sql) has 19 beginner-friendly T-SQL queries that reproduce the main KPIs (data checks, headline KPIs, monthly and quarterly trends, product, team and customer performance, stalled deals). Each query lists the result you should get.

## Repository Structure

```
CRM-Sales-Analytics/
├── README.md
├── CRM Sales Dashboard.pbix
├── pdf/
│   └── Sales Analytics Report.pdf
├── sql/
│   └── sales_pipeline_queries.sql
└── docs/
    └── dax_measures.md
```

## How to Use

1. Download `CRM Sales Dashboard.pbix` and open it in **Power BI Desktop** (free). The data is already inside the file.
2. Prefer not to install anything? Open the PDF in the `pdf/` folder to see every page.
3. To try the SQL, download the source CSV files from the dataset link above, import them into SQL Server and run the queries in order.

## Author

**Prakhar Patel** · Business Analyst · Microsoft Certified Power BI Data Analyst (PL-300)
[LinkedIn](https://www.linkedin.com/in/prakhar-patel-575846211) · prakhar25patel@gmail.com
