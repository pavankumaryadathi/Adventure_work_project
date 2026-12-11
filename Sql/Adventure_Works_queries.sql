CREATE DATABASE AdventureWorks_SQL;

USE AdventureWorks_SQL;

SELECT COUNT(*) 
FROM dimproduct; 

SELECT COUNT(*) AS total_rows
FROM factinternetsales;

DESCRIBE factinternetsales;

DESCRIBE fact_internet_sales_new;

-- UNION OF factinternetsales & fact_internet_sales_new

CREATE TABLE fact_sales AS

SELECT *
FROM factinternetsales

UNION ALL

SELECT *
FROM fact_internet_sales_new;

SELECT COUNT(*)
FROM fact_sales;

-- LEFT JOIN Dimproduct, DimProductcategory,DimproductSubcategory

ALTER TABLE fact_sales
RENAME COLUMN `ï»¿ProductKey`
TO ProductKey;

ALTER TABLE dimproductcategory
RENAME COLUMN `ï»¿ProductCategoryKey`
TO ProductCategoryKey;

ALTER TABLE dimproductsubcategory
RENAME COLUMN `ï»¿ProductSubCategoryKey`
TO ProductSubCategoryKey;

ALTER TABLE dimsalesterritory
RENAME COLUMN `ï»¿SalesTerritoryKey`
TO SalesTerritoryKey;

ALTER TABLE dimdate
RENAME COLUMN `ï»¿DateKey`
TO DateKey;

ALTER TABLE dimcustomer
RENAME COLUMN `ï»¿CustomerKey`
TO CustomerKey;

CREATE VIEW vw_product_sales AS

SELECT
    f.*,
    p.EnglishProductName AS ProductName,
    p.ProductSubcategoryKey,
    ps.EnglishProductSubcategoryName AS SubCategoryName,
    pc.EnglishProductCategoryName AS CategoryName

FROM fact_sales f

LEFT JOIN dimproduct p
    ON f.ProductKey = p.ProductKey

LEFT JOIN dimproductsubcategory ps
    ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey

LEFT JOIN dimproductcategory pc
    ON ps.ProductCategoryKey = pc.ProductCategoryKey;
    
SELECT *
FROM vw_product_sales
LIMIT 10;

CREATE OR REPLACE VIEW vw_complete_sales AS

SELECT
    f.*,

    c.FirstName,
    c.LastName,

    CONCAT(
        c.FirstName, ' ',
        IFNULL(CONCAT(c.MiddleName, ' '), ''),
        c.LastName
    ) AS CustomerFullName,

    d.FullDateAlternateKey AS OrderDateNew,

    t.SalesTerritoryRegion AS Region,
    t.SalesTerritoryCountry AS Country,
    t.SalesTerritoryGroup AS TerritoryGroup

FROM vw_product_sales f

LEFT JOIN dimcustomer c
    ON f.CustomerKey = c.CustomerKey

LEFT JOIN dimdate d
    ON f.OrderDateKey = d.DateKey

LEFT JOIN dimsalesterritory t
    ON f.SalesTerritoryKey = t.SalesTerritoryKey;
    
-- DATA CLEANING 

-- Duplicate records check

SELECT
    SalesOrderNumber,
    SalesOrderLineNumber,
    COUNT(*) AS DuplicateCount
FROM fact_sales
GROUP BY
    SalesOrderNumber,
    SalesOrderLineNumber
HAVING COUNT(*) > 1;

-- NULL values check

SELECT
    SUM(ProductKey IS NULL) AS NullProductKey,
    SUM(CustomerKey IS NULL) AS NullCustomerKey,
    SUM(OrderDateKey IS NULL) AS NullOrderDateKey,
    SUM(OrderQuantity IS NULL) AS NullQuantity,
    SUM(UnitPrice IS NULL) AS NullUnitPrice
FROM fact_sales;

-- Blank values check in Product

SELECT *
FROM dimproduct
WHERE TRIM(EnglishProductName) = ''
   OR EnglishProductName IS NULL;
   
-- Date validation

SELECT *
FROM fact_sales
WHERE STR_TO_DATE(
    CAST(OrderDateKey AS CHAR),
    '%Y%m%d'
) IS NULL;

-- Negative values check

SELECT *
FROM fact_sales
WHERE OrderQuantity < 0
   OR UnitPrice < 0
   OR SalesAmount < 0;
   
-- Q1. Lookup ProductName from Product sheet to Sales sheet

ALTER TABLE fact_sales
ADD COLUMN ProductName VARCHAR(255);

SET SQL_SAFE_UPDATES = 0;
UPDATE fact_sales f
LEFT JOIN dimproduct p
    ON f.ProductKey = p.ProductKey
SET f.ProductName = p.EnglishProductName;

SELECT ProductKey, ProductName
FROM fact_sales
LIMIT 10;

SET SQL_SAFE_UPDATES = 1;

-- Q2. Lookup CustomerFullName and Unit Price

ALTER TABLE fact_sales
ADD COLUMN CustomerFullName VARCHAR(255);
SET SQL_SAFE_UPDATES = 0;
UPDATE fact_sales f
INNER JOIN dimcustomer c
ON f.CustomerKey = c.CustomerKey
SET f.CustomerFullName = CONCAT_WS(' ',
    c.FirstName,
    c.MiddleName,
    c.LastName
)
WHERE f.CustomerFullName IS NULL;
    
SELECT CustomerKey, CustomerFullName
FROM fact_sales
LIMIT 20;

-- Q3. Date Calculations

ALTER TABLE fact_sales
ADD COLUMN Order_Date DATE,
ADD COLUMN SalesYear INT,
ADD COLUMN MonthNo INT,
ADD COLUMN MonthFullName VARCHAR(20),
ADD COLUMN Quarter VARCHAR(5),
ADD COLUMN YearMonth VARCHAR(10),
ADD COLUMN WeekdayNo INT,
ADD COLUMN WeekdayName VARCHAR(20),
ADD COLUMN FinancialMonth INT,
ADD COLUMN FinancialQuarter VARCHAR(5);


SET SQL_SAFE_UPDATES = 0;
UPDATE fact_sales
SET Order_Date = STR_TO_DATE(
    CAST(OrderDateKey AS CHAR),
    '%Y%m%d'
);

UPDATE fact_sales
SET
    SalesYear = YEAR(Order_Date),

    MonthNo = MONTH(Order_Date),

    MonthFullName = MONTHNAME(Order_Date),

    Quarter = CONCAT('Q', QUARTER(Order_Date)),

    YearMonth = DATE_FORMAT(Order_Date, '%Y-%b'),

    WeekdayNo = WEEKDAY(Order_Date) + 1,

    WeekdayName = DAYNAME(Order_Date),

    FinancialMonth = MOD(MONTH(Order_Date) + 5, 12) + 1,

    FinancialQuarter = CONCAT(
        'Q',
        FLOOR(MOD(MONTH(Order_Date) + 5, 12) / 3) + 1
    );
    

SELECT
    OrderDateKey,
    Order_Date,
    SalesYear,
    MonthNo,
    MonthFullName,
    Quarter,
    YearMonth,
    WeekdayNo,
    WeekdayName,
    FinancialMonth,
    FinancialQuarter
FROM fact_sales
LIMIT 20;

-- Q4. Calculate Sales Amount

SET SQL_SAFE_UPDATES = 0;
UPDATE fact_sales
SET SalesAmount =
    UnitPrice * OrderQuantity *
    (1 - UnitPriceDiscountPct);
    
-- Q5. Calculate Production Cost

SET SQL_SAFE_UPDATES = 0;
UPDATE fact_sales
SET TotalProductCost =
    ProductStandardCost * OrderQuantity;
    
-- Q6. Calculate Profit

ALTER TABLE fact_sales
ADD COLUMN Profit DOUBLE;

UPDATE fact_sales
SET Profit = SalesAmount - TotalProductCost;

-- Check Q4–Q6:

SELECT
    ProductName,
    OrderQuantity,
    UnitPrice,
    UnitPriceDiscountPct,
    SalesAmount,
    TotalProductCost,
    Profit
FROM fact_sales
LIMIT 20;

-- Q7. Month-wise Sales with Year Filter

SELECT
    SalesYear,
    MonthNo,
    MonthFullName,
    SUM(SalesAmount) AS TotalSales
FROM fact_sales
GROUP BY SalesYear, MonthNo, MonthFullName
ORDER BY SalesYear, MonthNo;

-- Q8. Year-wise Sales – Bar Chart

SELECT
    SalesYear,
    SUM(SalesAmount) AS TotalSales
FROM fact_sales
GROUP BY SalesYear
ORDER BY SalesYear;

-- Q9. Month-wise Sales – Line Chart

SELECT
    MonthNo,
    MonthFullName,
    SUM(SalesAmount) AS TotalSales
FROM fact_sales
GROUP BY MonthNo, MonthFullName
ORDER BY MonthNo;

-- Q10. Quarter-wise Sales – Pie Chart

SELECT
    Quarter,
    SUM(SalesAmount) AS TotalSales
FROM fact_sales
GROUP BY Quarter
ORDER BY Quarter;

-- Q11. Year and Month-wise SalesAmount & ProductionCost – Combo Chart

SELECT
    SalesYear,
    MonthNo,
    MonthFullName,
    SUM(SalesAmount) AS TotalSales,
    SUM(TotalProductCost) AS ProductionCost
FROM fact_sales
GROUP BY SalesYear, MonthNo, MonthFullName
ORDER BY SalesYear, MonthNo;

-- 12.Build addtional KPI /Charts for Performance by Products, Customers, Region

-- Kpis 

SELECT
    ROUND(SUM(SalesAmount), 2) AS Total_Sales,

    ROUND(SUM(TotalProductCost), 2) AS Total_Production_Cost,

    ROUND(
        SUM(SalesAmount) - SUM(TotalProductCost), 2
    ) AS Total_Profit,

    ROUND(
        (SUM(SalesAmount) - SUM(TotalProductCost))
        / NULLIF(SUM(SalesAmount), 0) * 100,
        2
    ) AS Profit_Margin_Percentage,

    COUNT(DISTINCT SalesOrderNumber) AS Total_Orders,

    COUNT(DISTINCT CustomerKey) AS Total_Customers,

    SUM(OrderQuantity) AS Total_Quantity_Sold,

    ROUND(
        SUM(SalesAmount) /
        NULLIF(COUNT(DISTINCT SalesOrderNumber), 0),
        2
    ) AS Average_Order_Value,

    ROUND(AVG(UnitPrice), 2) AS Average_Unit_Price

FROM fact_sales;

-- A. Product-wise Sales

SELECT
    ProductName,
    SUM(OrderQuantity) AS TotalQuantity,
    SUM(SalesAmount) AS TotalSales,
    SUM(Profit) AS TotalProfit
FROM fact_sales
GROUP BY ProductName
ORDER BY TotalSales DESC;

-- B. Customer-wise Sales

SELECT
    CustomerFullName,
    SUM(SalesAmount) AS TotalSales,
    SUM(Profit) AS TotalProfit,
    COUNT(DISTINCT SalesOrderNumber) AS TotalOrders
FROM fact_sales
GROUP BY CustomerFullName
ORDER BY TotalSales DESC;

-- C. Region-wise Sales

SELECT
    t.SalesTerritoryRegion,
    t.SalesTerritoryCountry,
    SUM(f.SalesAmount) AS TotalSales,
    SUM(f.TotalProductCost) AS ProductionCost,
    SUM(f.Profit) AS TotalProfit
FROM fact_sales f
LEFT JOIN dimsalesterritory t
    ON f.SalesTerritoryKey = t.SalesTerritoryKey
GROUP BY
    t.SalesTerritoryRegion,
    t.SalesTerritoryCountry
ORDER BY TotalSales DESC;









    
 




