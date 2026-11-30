# DAX Measures Used in the Report

All measures live in one table called `_Measures`. Each one is explained in simple words, with the value it should return when no slicers are selected, so you can check the model.

> **Table names used below:** `'Sales Pipeline'` (fact table), `Accounts`, `Products`, `Dim_Date` (date table).
> If your model uses different names, rename them in the formulas.

---

## 1. Core measures

| Measure | What it answers | Expected value |
|---|---|---|
| Total Opportunities | How many opportunities are there? | 8,800 |
| Won Opportunities | How many were won? | 4,238 |
| Lost Opportunities | How many were lost? | 2,473 |
| Open Opportunities | How many are still open? | 2,089 |
| Won Revenue | How much revenue did we win? | $10,005,534 |
| Win Rate | What share of closed deals did we win? | 63.15% |
| Average Deal Size (Won) | How big is a typical won deal? | $2,361 |
| Average Sales Cycle (Days) | How long does a deal take to close? | 47.99 days |

```DAX
Total Opportunities = COUNTROWS('Sales Pipeline')

Won Opportunities =
CALCULATE([Total Opportunities], 'Sales Pipeline'[deal_stage] = "Won")

Lost Opportunities =
CALCULATE([Total Opportunities], 'Sales Pipeline'[deal_stage] = "Lost")

Open Opportunities =
CALCULATE([Total Opportunities], 'Sales Pipeline'[deal_stage] IN {"Engaging", "Prospecting"})

Closed Opportunities = [Won Opportunities] + [Lost Opportunities]

Won Revenue =
CALCULATE(SUM('Sales Pipeline'[close_value]), 'Sales Pipeline'[deal_stage] = "Won")

Win Rate = DIVIDE([Won Opportunities], [Closed Opportunities])

Average Deal Size (Won) = DIVIDE([Won Revenue], [Won Opportunities])

Average Sales Cycle (Days) =
AVERAGEX(
    FILTER(
        'Sales Pipeline',
        NOT ISBLANK('Sales Pipeline'[close_date]) &&
        NOT ISBLANK('Sales Pipeline'[engage_date])
    ),
    DATEDIFF('Sales Pipeline'[engage_date], 'Sales Pipeline'[close_date], DAY)
)
```

**In simple words**
- `CALCULATE` runs a calculation after changing the filter. Here it limits the count to one deal stage.
- Win rate divides won deals by **closed** deals (won + lost), because open deals have no result yet.
- `DIVIDE` is safer than `/`, because it returns blank instead of an error when the bottom number is zero.
- The sales cycle only uses deals that have both dates, so open deals are left out.

---

## 2. Time intelligence

| Measure | What it answers | Expected value |
|---|---|---|
| Won Revenue PM | Revenue in the previous month | (per month) |
| MoM Growth % | Month-over-month growth, for charts | Apr -36.4% ... Dec +20.5% |
| Latest Month MoM % | Growth of the last month in the data, for a card | +20.52% (Dec vs Nov 2017) |
| Previous Quarter Won Revenue | Revenue in the previous quarter | (per quarter) |
| QoQ Growth % | Quarter-over-quarter growth, for charts | Q3 -3.4%, Q4 -6.0% |
| Latest Quarter QoQ % | Growth of the last quarter, for a card | -6.0% (Q4 vs Q3 2017) |
| Current Quarter Revenue | Revenue of the last quarter in the data | $2,802,496 |
| Opportunities Created | Opportunities opened per month | 8,300 in total |

```DAX
Won Revenue PM =
CALCULATE([Won Revenue], DATEADD(Dim_Date[Date], -1, MONTH))

MoM Growth % =
DIVIDE([Won Revenue] - [Won Revenue PM], [Won Revenue PM])

Latest Month MoM % =
VAR LastCloseDate =
    CALCULATE(MAX('Sales Pipeline'[close_date]), REMOVEFILTERS(Dim_Date))
VAR LastYear  = YEAR(LastCloseDate)
VAR LastMonth = MONTH(LastCloseDate)
RETURN
    CALCULATE(
        DIVIDE([Won Revenue] - [Won Revenue PM], [Won Revenue PM]),
        REMOVEFILTERS(Dim_Date),
        Dim_Date[Year] = LastYear,
        Dim_Date[Month Number] = LastMonth
    )

Previous Quarter Won Revenue =
CALCULATE([Won Revenue], PREVIOUSQUARTER(Dim_Date[Date]))

QoQ Growth % =
DIVIDE([Won Revenue] - [Previous Quarter Won Revenue], [Previous Quarter Won Revenue])

Latest Quarter QoQ % =
VAR LastCloseDate =
    CALCULATE(MAX('Sales Pipeline'[close_date]), REMOVEFILTERS(Dim_Date))
VAR LastYear = YEAR(LastCloseDate)
VAR LastQtr  = "Q" & QUARTER(LastCloseDate)
RETURN
    CALCULATE(
        DIVIDE([Won Revenue] - [Previous Quarter Won Revenue], [Previous Quarter Won Revenue]),
        REMOVEFILTERS(Dim_Date),
        Dim_Date[Year] = LastYear,
        Dim_Date[Quarter] = LastQtr
    )

Current Quarter Revenue =
VAR LastCloseDate =
    CALCULATE(MAX('Sales Pipeline'[close_date]), REMOVEFILTERS(Dim_Date))
VAR LastYear = YEAR(LastCloseDate)
VAR LastQtr  = "Q" & QUARTER(LastCloseDate)
RETURN
    CALCULATE(
        [Won Revenue],
        REMOVEFILTERS(Dim_Date),
        Dim_Date[Year] = LastYear,
        Dim_Date[Quarter] = LastQtr
    )

Opportunities Created =
CALCULATE(
    [Total Opportunities],
    USERELATIONSHIP(Dim_Date[Date], 'Sales Pipeline'[engage_date]),
    NOT ISBLANK('Sales Pipeline'[engage_date])
)
```

**In simple words**
- `DATEADD(..., -1, MONTH)` moves the date filter back one month, so we can compare this month with the last one.
- **Why the "Latest ..." versions exist:** a card has no month on its axis, so the plain `MoM Growth %` has nothing to compare and shows a misleading number (12.75%). The "Latest" versions first find the last month in the data, then calculate for that month only.
- **Why `DIVIDE` has no third argument:** a third argument of `0` would show "0% growth" for the first period, which is wrong. A blank is the honest answer when there is nothing to compare.
- `USERELATIONSHIP` switches on the second date relationship (`engage_date`) for one calculation. The main relationship is on `close_date`.

---

## 3. Pipeline health

| Item | Type | What it answers | Expected value |
|---|---|---|---|
| Estimated Open Pipeline Value | Measure | What are open deals worth at list price? | $4,966,215 |
| Opportunity Age (Days) | Calculated column | How long has an Engaging deal been open? | 9 to 423 days, average about 199 |
| Stalled Opportunities | Measure | How many Engaging deals are older than the average sales cycle? | 1,556 |

```DAX
Estimated Open Pipeline Value =
SUMX(
    FILTER('Sales Pipeline', 'Sales Pipeline'[deal_stage] IN {"Engaging", "Prospecting"}),
    RELATED(Products[sales_price])
)

-- Calculated column on the 'Sales Pipeline' table (not a measure)
Opportunity Age (Days) =
VAR AsOfDate =
    CALCULATE(MAX('Sales Pipeline'[close_date]), REMOVEFILTERS())
RETURN
    IF(
        'Sales Pipeline'[deal_stage] = "Engaging",
        DATEDIFF('Sales Pipeline'[engage_date], AsOfDate, DAY)
    )

Stalled Opportunities =
VAR AvgCycle =
    CALCULATE([Average Sales Cycle (Days)], REMOVEFILTERS('Sales Pipeline'))
RETURN
    CALCULATE(
        [Total Opportunities],
        'Sales Pipeline'[deal_stage] = "Engaging",
        FILTER(
            'Sales Pipeline',
            'Sales Pipeline'[Opportunity Age (Days)] > AvgCycle
        )
    )
```

**In simple words**
- Open deals have **no amount** in the data. Only won deals do. So open pipeline is **estimated** by giving each open deal its product's list price. This is labeled "Estimated" in the report.
- `SUMX` goes through each open deal, looks up its product's price with `RELATED`, and adds them up.
- **"Today" is the last close date in the data (31 Dec 2017).** Using `TODAY()` would make every 2017 deal look about nine years old.
- **Why the average is stored in `AvgCycle` first:** if the average is calculated inside `FILTER`, DAX recalculates it for every row, and every deal looks stalled (1,589). Calculating it once gives the correct 1,556.

---

## 4. Sort helper columns

DAX cannot sort deal stages in business order on its own, so the report uses two small calculated columns:

```DAX
Order Stage =
SWITCH(
    'Sales Pipeline'[deal_stage],
    "Prospecting", 1,
    "Engaging",    2,
    "Won",         3,
    "Lost",        4
)

Deal Stage (Sorted) = 'Sales Pipeline'[deal_stage]
```

`Deal Stage (Sorted)` is set to **Sort by Column → Order Stage** and is the field used in the funnel. A copy of the column is needed because sorting `deal_stage` by a column that is calculated from it causes a "circular dependency" error.

---

## 5. Sales team, customers and narrative

| Measure | What it answers | Expected value |
|---|---|---|
| Qualified Win Rate | Win rate, only for agents with enough closed deals | Top agent Hayden Neloms 70.39% |
| Active Customers | How many customers have won revenue? | 85 |
| Avg Revenue per Customer | Average won revenue per customer | $117.7K |
| % of Total Revenue | Share of revenue in the current selection | 100% total |
| US Revenue Share % | How much revenue comes from the US? | 84.2% |
| Win Rate Trend Message | One-line summary shown in the page header | "Win rate is roughly flat month-over-month." |

```DAX
Qualified Win Rate =
IF([Closed Opportunities] >= 50, [Win Rate])

Active Customers =
CALCULATE(DISTINCTCOUNT('Sales Pipeline'[account]), 'Sales Pipeline'[deal_stage] = "Won")

Avg Revenue per Customer = DIVIDE([Won Revenue], [Active Customers])

% of Total Revenue =
DIVIDE([Won Revenue], CALCULATE([Won Revenue], ALLSELECTED()))

US Revenue Share % =
DIVIDE(
    CALCULATE([Won Revenue], Accounts[office_location] = "US"),
    CALCULATE([Won Revenue], ALLSELECTED(Accounts))
)

Win Rate Trend Message =
VAR CurrentWR = [Win Rate]
VAR PriorWR   = CALCULATE([Win Rate], DATEADD(Dim_Date[Date], -1, MONTH))
VAR Delta     = CurrentWR - PriorWR
RETURN
    SWITCH(
        TRUE(),
        ISBLANK(PriorWR), "Not enough history to compare.",
        Delta >  0.02, "Win rate improved by " & FORMAT(Delta, "0.0%") & " vs. last month.",
        Delta < -0.02, "Win rate declined by " & FORMAT(ABS(Delta), "0.0%") & " vs. last month.",
        "Win rate is roughly flat month-over-month."
    )
```

**In simple words**
- `Qualified Win Rate` hides the rate for agents with fewer than 50 closed deals, so a tiny sample cannot appear in the Top 5 or Bottom 5. In this data every agent has at least 79 closed deals, so it acts as a safety rule for future data.
- `ALLSELECTED` keeps the slicer choices but ignores the row of the visual, which is what a "share of total" needs.
- `SWITCH(TRUE(), ...)` checks each condition from top to bottom and returns the first one that is true. A change of less than 2 percentage points counts as "flat".

---

## 6. Power Query steps (data preparation)

| Step | Why |
|---|---|
| Replace `GTXPro` with `GTX Pro` in the pipeline | It did not match the products table and would have broken 1,480 rows (17% of the data) |
| Fix `technolgy` to `technology` and `Philipines` to `Philippines` | Typos created split categories and a country that could not be found |
| Capitalize the sector names | They were all lowercase |
| Change `United States` to `US` | Shorter label for charts and the US share measure |
| Set `engage_date` and `close_date` to Date type, day-first | They were text in DD-MM-YYYY format |
| Replace blank `subsidiary_of` with `Independent` | Clearer than a blank on the customer page |
| Keep `data_dictionary.csv` out of the model | It is documentation, not data |
