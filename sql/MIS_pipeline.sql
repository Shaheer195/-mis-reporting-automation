/* =====================================================================
   MIS reporting pipeline - SQL Server (Express)
   All data is SIMULATED (see data-generator/generate_data.py).
   Run in SSMS, one section at a time, on a fresh instance.
   Sections 1-2 run once. Sections 3-6 can be re-run (CREATE OR ALTER).
   ===================================================================== */

/* ---------- 1. Database, schemas, tables ---------- */
CREATE DATABASE MISDB;
GO
USE MISDB;
GO
CREATE SCHEMA stg;
GO
CREATE SCHEMA rpt;
GO

-- Staging keeps every column as text so a bad value never blocks the load.
CREATE TABLE stg.Sales_Raw (
    OrderID NVARCHAR(50), OrderDate NVARCHAR(50), StoreCode NVARCHAR(50),
    Category NVARCHAR(100), Quantity NVARCHAR(50), UnitPrice NVARCHAR(50),
    Discount NVARCHAR(50), Returned NVARCHAR(10),
    SourceFile NVARCHAR(260) NULL,
    LoadedAt DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);
GO
-- The view hides SourceFile/LoadedAt so BULK INSERT matches the CSV columns.
CREATE VIEW stg.vw_Sales_Raw_Load AS
SELECT OrderID, OrderDate, StoreCode, Category, Quantity, UnitPrice, Discount, Returned
FROM stg.Sales_Raw;
GO

CREATE TABLE rpt.DimStore (
    StoreCode CHAR(3) PRIMARY KEY, StoreName VARCHAR(50), Region VARCHAR(20)
);
CREATE TABLE rpt.FactSales (
    OrderID INT PRIMARY KEY, OrderDate DATE NOT NULL, StoreCode CHAR(3) NOT NULL,
    Category VARCHAR(50), Quantity INT, UnitPrice DECIMAL(12,2), Discount DECIMAL(4,2),
    IsReturned BIT, GrossSales DECIMAL(14,2), NetSales DECIMAL(14,2)
);
CREATE TABLE rpt.LoadLog (
    LogID INT IDENTITY PRIMARY KEY, RunAt DATETIME2 DEFAULT SYSDATETIME(),
    RowsStaged INT, RowsLoaded INT, RowsRejected INT
);
GO

/* ---------- 2. Stores and targets ---------- */
INSERT INTO rpt.DimStore VALUES
('KOC','Kochi','Central'), ('KZH','Kozhikode','North'), ('TCR','Thrissur','Central'),
('TVM','Trivandrum','South'), ('KNR','Kannur','North');
GO
/* Targets: import data-generator output targets.csv with
   SSMS > right-click MISDB > Tasks > Import Flat File
   (schema rpt, table FactTarget, MonthStart = date, SalesTarget = int,
   StoreCode = char(3), no primary key).
   Then check the months: SELECT DISTINCT MonthStart FROM rpt.FactTarget;
   They must be the 1st of Jan..Nov 2026. If the wizard swapped day and
   month (e.g. 2026-01-11), fix with:
     UPDATE rpt.FactTarget
     SET MonthStart = DATEFROMPARTS(YEAR(MonthStart), DAY(MonthStart), 1)
     WHERE MONTH(MonthStart) = 1 AND DAY(MonthStart) <> 1;
*/

/* ---------- 3. Load one file into staging ---------- */
-- Row terminator 0x0a because the generated CSVs use LF line endings.
-- The SQL Server service account needs read access to the folder.
CREATE OR ALTER PROCEDURE stg.usp_LoadFile @FilePath NVARCHAR(260) AS
BEGIN
    DECLARE @sql NVARCHAR(MAX) =
        N'BULK INSERT stg.vw_Sales_Raw_Load FROM ''' + @FilePath +
        N''' WITH (FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0a'', FIRSTROW = 2, TABLOCK);';
    EXEC sp_executesql @sql;
    UPDATE stg.Sales_Raw SET SourceFile = @FilePath WHERE SourceFile IS NULL;
END;
GO

/* ---------- 4. Clean into the reporting table + data quality log ---------- */
CREATE OR ALTER PROCEDURE rpt.usp_RefreshFactSales AS
BEGIN
    SET NOCOUNT ON;
    TRUNCATE TABLE rpt.FactSales;

    WITH cleaned AS (
        SELECT TRY_CAST(OrderID AS INT) AS OrderID,
               TRY_CAST(OrderDate AS DATE) AS OrderDate,
               UPPER(LTRIM(RTRIM(StoreCode))) AS StoreCode,
               LTRIM(RTRIM(Category)) AS Category,
               TRY_CAST(Quantity AS INT) AS Quantity,
               TRY_CAST(UnitPrice AS DECIMAL(12,2)) AS UnitPrice,
               TRY_CAST(Discount AS DECIMAL(4,2)) AS Discount,
               CASE WHEN UPPER(LTRIM(RTRIM(Returned))) = 'Y' THEN 1 ELSE 0 END AS IsReturned,
               ROW_NUMBER() OVER (PARTITION BY OrderID ORDER BY LoadedAt) AS rn
        FROM stg.Sales_Raw
    )
    INSERT INTO rpt.FactSales
        (OrderID, OrderDate, StoreCode, Category, Quantity, UnitPrice, Discount, IsReturned, GrossSales, NetSales)
    SELECT OrderID, OrderDate, StoreCode, Category, Quantity, UnitPrice, Discount, IsReturned,
           Quantity * UnitPrice,
           Quantity * UnitPrice * (1 - Discount)
    FROM cleaned
    WHERE rn = 1
      AND OrderID IS NOT NULL AND OrderDate IS NOT NULL
      AND Quantity > 0 AND UnitPrice > 0 AND Discount IS NOT NULL
      AND StoreCode IN (SELECT StoreCode FROM rpt.DimStore);

    INSERT INTO rpt.LoadLog (RowsStaged, RowsLoaded, RowsRejected)
    SELECT s.c, l.c, s.c - l.c
    FROM (SELECT COUNT(*) AS c FROM stg.Sales_Raw) s
    CROSS JOIN (SELECT COUNT(*) AS c FROM rpt.FactSales) l;
END;
GO

/* ---------- 5. KPI views (read by Power BI) ---------- */
CREATE OR ALTER VIEW rpt.vw_MonthlyStoreKPI AS
SELECT DATEFROMPARTS(YEAR(f.OrderDate), MONTH(f.OrderDate), 1) AS MonthStart,
       f.StoreCode, s.StoreName, s.Region,
       COUNT(*) AS Orders,
       SUM(f.NetSales) AS NetSales,
       SUM(CASE WHEN f.IsReturned = 1 THEN 1 ELSE 0 END) AS ReturnedOrders
FROM rpt.FactSales f
JOIN rpt.DimStore s ON s.StoreCode = f.StoreCode
GROUP BY DATEFROMPARTS(YEAR(f.OrderDate), MONTH(f.OrderDate), 1), f.StoreCode, s.StoreName, s.Region;
GO
CREATE OR ALTER VIEW rpt.vw_MonthlyKPI_Summary AS
SELECT k.MonthStart, k.StoreCode, k.StoreName, k.Region, k.Orders, k.NetSales, k.ReturnedOrders,
       t.SalesTarget,
       k.NetSales / NULLIF(t.SalesTarget, 0) AS TargetAchievement,
       LAG(k.NetSales) OVER (PARTITION BY k.StoreCode ORDER BY k.MonthStart) AS PrevMonthSales,
       (k.NetSales - LAG(k.NetSales) OVER (PARTITION BY k.StoreCode ORDER BY k.MonthStart))
         / NULLIF(LAG(k.NetSales) OVER (PARTITION BY k.StoreCode ORDER BY k.MonthStart), 0) AS MoMGrowth
FROM rpt.vw_MonthlyStoreKPI k
LEFT JOIN rpt.FactTarget t ON t.StoreCode = k.StoreCode AND t.MonthStart = k.MonthStart;
GO

/* ---------- 6. One command: reload the whole folder ---------- */
-- Change the default folder to where your sales_*.csv files live (keep the trailing backslash).
CREATE OR ALTER PROCEDURE rpt.usp_RunMonthlyLoad
    @Folder NVARCHAR(200) = 'C:\MIS REPORT ANALYSIS PROJECT\MIS\incoming\' AS
BEGIN
    SET NOCOUNT ON;
    TRUNCATE TABLE stg.Sales_Raw;

    CREATE TABLE #files (subdirectory NVARCHAR(260), depth INT, isfile BIT);
    INSERT INTO #files EXEC master.sys.xp_dirtree @Folder, 1, 1;

    DECLARE @f NVARCHAR(260);
    DECLARE c CURSOR FOR
        SELECT subdirectory FROM #files WHERE isfile = 1 AND subdirectory LIKE 'sales_%.csv';
    OPEN c;
    FETCH NEXT FROM c INTO @f;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @path NVARCHAR(260) = @Folder + @f;
        EXEC stg.usp_LoadFile @FilePath = @path;
        FETCH NEXT FROM c INTO @f;
    END
    CLOSE c;
    DEALLOCATE c;
    DROP TABLE #files;

    EXEC rpt.usp_RefreshFactSales;
END;
GO

/* ---------- Run and check ---------- */
-- EXEC rpt.usp_RunMonthlyLoad;
-- SELECT * FROM rpt.LoadLog ORDER BY RunAt DESC;   -- rejected rows = duplicates
