/*
========================================================
File: 02_Product_cleaning.sql
Database: Oracle Database

Purpose:
    Validate and clean raw invoice data before order-shipment-invoice reconciliation.

Source Table:
    STG_PRODUCT

Target Table:
    PRODUCT_CLEAN

Dependencies:
    NA

Data Quality Rules:
    NA

Assumptions:
    All the product naming formats used in the other table should follow the product table.
    The mapping between product ID and product name shall be based on the Customer Data Table; if the Product Data Table lacks complete relevant information, it shall be marked as "Unknown."

Execution:
    1. Create staging and clean tables.
    2. Import the raw CSV into the staging table.
    3. Execute validation and cleaning statements.
    4. Verify record counts before committing.
========================================================
*/


--Create the raw data table for PRODUCT and manually import the initial data via SQL Developer. Import data manually
CREATE TABLE STG_PRODUCT (

        product_id              VARCHAR2(50),
        product_name            VARCHAR2(300),
        category                VARCHAR2(250),
        uom                     VARCHAR2(250),
        list_price_usd          VARCHAR2(20),
        standard_unit_cost_usd  VARCHAR2(20),
        standard_lead_days      VARCHAR2(20)
);
SELECT * FROM STG_PRODUCT;

--Check for duplicate data; PRODUCT_ID is the primary key
SELECT COUNT(*) AS TOTAL_DATA,
       COUNT(DISTINCT(TRIM(PRODUCT_ID))) AS DIST_PRODUCT_ID_NUM
FROM STG_PRODUCT;

--Check ID is NULL OR NOT
SELECT * FROM STG_PRODUCT WHERE PRODUCT_ID IS NULL;

--CHECK ID FORMAT
SELECT * FROM STG_PRODUCT WHERE NOT REGEXP_LIKE(PRODUCT_ID, '^P[0-9]{3}$');

--Check each field for null values
SELECT COUNT(*) AS TOTAL_DATA_NUM,
       COUNT(*) - COUNT(TRIM(PRODUCT_NAME)) AS TOTAL_PRODUCT_NAME_NUM,
       COUNT(*) - COUNT(TRIM(CATEGORY)) AS TOTAL_CATEGORY_NUM,
       COUNT(*) - COUNT(TRIM(UOM)) AS TOTAL_UOM_NUM,
       COUNT(*) - COUNT(TRIM(LIST_PRICE_USD)) AS TOTAL_LIST_PRICE_USD_NUM,
       COUNT(*) - COUNT(TRIM(STANDARD_UNIT_COST_USD)) AS TOTAL_STANDARD_UNIT_COST_USD_NUM,
       COUNT(*) - COUNT(TRIM(STANDARD_LEAD_DAYS)) AS TOTAL_STANDARD_LEAD_DAYS_NUM
FROM STG_PRODUCT;

--Check the spelling of each WORD field
SELECT CATEGORY, COUNT(*) FROM STG_PRODUCT GROUP BY CATEGORY;
SELECT UOM, COUNT(*) FROM STG_PRODUCT GROUP BY UOM;

--Chcek the NAME field format
SELECT * FROM STG_PRODUCT WHERE NOT REGEXP_LIKE(PRODUCT_NAME, '^[A-Z][a-z]+( [A-Z][a-z]+)* [0-9]+$');

--Check if number field has issue or not
SELECT * FROM STG_PRODUCT WHERE VALIDATE_CONVERSION(LIST_PRICE_USD AS NUMBER) = 0;
SELECT * FROM STG_PRODUCT WHERE VALIDATE_CONVERSION(STANDARD_UNIT_COST_USD AS NUMBER) = 0;
SELECT * FROM STG_PRODUCT WHERE VALIDATE_CONVERSION(STANDARD_LEAD_DAYS AS NUMBER) = 0;

--CHECK if there are duplicated customer name
SELECT PRODUCT_NAME, COUNT(*) AS NUM_ROW FROM STG_PRODUCT GROUP BY PRODUCT_NAME HAVING COUNT(*) >1;

--CREATE PRODUCT_CLEAN TABLE
CREATE TABLE PRODUCT_CLEAN (
        product_id              VARCHAR2(50),
        product_name            VARCHAR2(300),
        category                VARCHAR2(250),
        uom                     VARCHAR2(250),
        list_price_usd          NUMBER,
        standard_unit_cost_usd  NUMBER,
        standard_lead_days      NUMBER,
        
        CONSTRAINT PK_PRODUCT_CLEAN PRIMARY KEY(product_id));

--INSERT product data to the customer_clean table
INSERT INTO PRODUCT_CLEAN(
        product_id,             
        product_name,            
        category,              
        uom,                    
        list_price_usd,         
        standard_unit_cost_usd,  
        standard_lead_days
)
SELECT 
        product_id,             
        product_name,            
        category,              
        uom,                    
        TO_NUMBER(list_price_usd),         
        TO_NUMBER(standard_unit_cost_usd),  
        TO_NUMBER(standard_lead_days)
        
FROM STG_PRODUCT;

SELECT * FROM PRODUCT_CLEAN;

COMMIT;
