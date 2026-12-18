# Automated MIS Reporting System

Built by Shaheer · Data Analyst (SQL, Power BI, Excel)

An end-to-end reporting pipeline: monthly sales files land in a folder, and one command cleans them into a SQL Server reporting database that feeds an Excel MIS pack and a Power BI executive dashboard.

> **Note: all data in this project is simulated.** The 11 monthly sales files (Jan–Nov 2026, five stores) were created with a Python sample-data script (`data-generator/generate_data.py`) that adds duplicate rows and messy store codes on purpose, to test the cleaning logic. The numbers do not represent any real business.

![Executive dashboard](docs/dashboard.png)

**Demo video:** [Watch the 2-minute demo](https://youtu.be/1gNBiwj_2p4)

## Business problem

Every month someone merges the sales files by hand, fixes duplicates and inconsistent store codes, and rebuilds the report. It is slow, and two people can end up with different totals. This project automates that work and records data quality evidence on every run.

## Architecture

1. Monthly CSV files land in one folder (`incoming`).
2. **Excel** (Power Query, Power Pivot, XLOOKUP) merges and cleans them into a manual MIS pack, the "before" version.
3. **SQL Server** loads the same files into a staging table, cleans them into a reporting table, and exposes KPI views.
4. **Power BI** reads the SQL tables and views and shows a one-page executive summary.
5. A **batch file** (`sql/run_monthly_load.bat`) runs the SQL load with one command. It can be scheduled with Windows Task Scheduler.

### Excel MIS pack (Jan–Oct 2026)

The Excel pack is the manual "before" version and covers January to October. November is kept aside as the test month used to demonstrate the automated load in SQL and Power BI.

![Excel MIS pack](docs/excel_pack.png)

## Tools

Excel (Power Query, Power Pivot, XLOOKUP), SQL Server Express, SSMS, Power BI Desktop (DAX), Python (pandas, NumPy) for the sample data, Windows batch + `sqlcmd`.

## Data model

- `stg.Sales_Raw`: every column kept as text, so a bad value never blocks the load.
- `rpt.FactSales`: typed, deduplicated, store codes trimmed and upper-cased, `GrossSales` and `NetSales` calculated.
- `rpt.DimStore`, `rpt.FactTarget`: store details and monthly targets.
- `rpt.LoadLog`: rows staged, loaded and rejected for every run.
- Views `rpt.vw_MonthlyStoreKPI` and `rpt.vw_MonthlyKPI_Summary`: monthly KPIs, target achievement and month-over-month growth.
- Power BI star schema: `DimStore` and `DimDate` filter `FactSales` and `FactTarget`.

## Data quality

| Check | Result |
|---|---|
| Rows staged (11 files) | 12,594 |
| Clean rows loaded | 12,539 |
| Rows rejected | 55 (5 duplicate OrderIDs per file) |
| Messy store codes (e.g. ` koc `) | Trimmed and upper-cased, kept, not rejected |

Every run writes a row to `rpt.LoadLog`:

![Load log](docs/loadlog.png)

LogID 6 is a test run with November's file removed (10 files). LogID 7 is the same load with November restored.

## Reconciliation

Net Sales for one store and month was compared across SQL and Power BI (for example Kannur, Nov 2026: 3,440,033.35 in both). Differences of a few cents come from rounding each row to 2 decimals in SQL.

## Findings (simulated data)

- Jan–Nov 2026: about 202M in net sales from 12,539 orders, average order value about 16,118, return rate 5.74%.
- Overall target achievement was 95.09%. By store: Thrissur 104.0%, Kozhikode 98.0%, Kannur 95.1%, Kochi 91.7%, Trivandrum 87.9%.
- November was the weakest month: net sales fell about 17% from October and all five stores finished below target.

These findings only show that the dashboard works. They are not conclusions about a real business.

## How to run it

1. **Generate data:** `pip install pandas numpy`, then `python data-generator/generate_data.py`. It creates `monthly_sales/`, `targets.csv` and `stores.csv`.
2. **Folders:** copy the sales files into a folder such as `C:\MIS REPORT ANALYSIS PROJECT\MIS\incoming`, and give the SQL Server service account read access to it.
3. **Database:** run `sql/MIS_pipeline.sql` in SSMS section by section, then import `targets.csv` as `rpt.FactTarget` (instructions inside the script).
4. **Load:** `EXEC rpt.usp_RunMonthlyLoad;` (or double-click `sql/run_monthly_load.bat`). Check `rpt.LoadLog`.
5. **Dashboard:** open `powerbi/*.pbix`, point the data source to `.\SQLEXPRESS` / `MISDB`, and click Refresh.

To test the automation: take one month's file out of the folder, run the load, refresh Power BI, and watch that month disappear. Put it back, run again, and it returns.

## Known limitations

- The Excel pack covers Jan–Oct only; November is the automation test month.
- Power BI is refreshed manually in Desktop. Scheduled refresh in the Power BI Service needs a gateway and was not set up.
- The date table covers 2026 only.
- The sample data has no currency.

## Repository layout

```
data-generator/   Python script that creates the simulated files
sql/              pipeline script and the batch file
excel/            Excel MIS pack
powerbi/          Power BI report
docs/             screenshots
```
