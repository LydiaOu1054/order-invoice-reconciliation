/*
========================================================
File: 01_Customer_cleaning.sql
Database: Oracle Database

Purpose:
    Validate and clean raw invoice data before order-shipment-invoice reconciliation.

Source Table:
    STG_CUSTOMER

Target Table:
    CUSTOMER_CLEAN

Dependencies:
    NA

Data Quality Rules:
    NA

Assumptions:
    All customer naming formats in other tables should follow the customer table.
    The mapping between Customer ID and Customer Name shall be based on the Customer Data Table; if the Customer Data Table lacks complete relevant information, it shall be marked as "Unknown."

Execution:
    1. Create staging and clean tables.
    2. Import the raw CSV into the staging table.
    3. Execute validation and cleaning statements.
    4. Verify record counts before committing.
========================================================
*/


--Create the raw data table for CUSTOMER and manually import the initial data via SQL Developer. Import data manually
CREATE TABLE STG_CUSTOMER (
        customer_id             VARCHAR2(50),
        customer_name           VARCHAR2(250),
        segment                 VARCHAR2(200),
        industry                VARCHAR2(200),
        city                    VARCHAR2(200),
        state                   VARCHAR2(200),
        region                  VARCHAR2(200),
        payment_terms_days      VARCHAR2(50)
);
SELECT * FROM stg_customer;

--Check for duplicate ID data; CUSTOMER_ID is the primary key
SELECT COUNT(*) AS TOTAL_DATA,
       COUNT(DISTINCT(TRIM(CUSTOMER_ID))) AS DIST_CUSTOMER_ID_NUM
FROM STG_CUSTOMER;


--Check ID is NULL OR NOT
SELECT *FROM STG_CUSTOMER WHERE CUSTOMER_ID IS NULL;

--CHECK ID FORMAT
SELECT * FROM STG_CUSTOMER WHERE NOT REGEXP_LIKE(CUSTOMER_ID, '^C[0-9]{3}$');

--Check each field for null values
SELECT COUNT(*) AS TOTAL_DATA_NUM,
       COUNT(*) - COUNT(TRIM(CUSTOMER_NAME)) AS TOTAL_CUSTOMER_NAME_NUM,
       COUNT(*) - COUNT(TRIM(SEGMENT)) AS TOTAL_SEGMENT_NUM,
       COUNT(*) - COUNT(TRIM(INDUSTRY)) AS TOTAL_INDUSTRY_NUM,
       COUNT(*) - COUNT(TRIM(CITY)) AS TOTAL_CITY_NUM,
       COUNT(*) - COUNT(TRIM(STATE)) AS TOTAL_STATE_NUM,
       COUNT(*) - COUNT(TRIM(REGION)) AS TOTAL_REGION_NUM,
       COUNT(*) - COUNT(TRIM(PAYMENT_TERMS_DAYS)) AS TOTAL_PAYMENT_TERMS_DAYS_NUM
FROM STG_CUSTOMER;

--Check the spelling of each WORD field
SELECT SEGMENT, COUNT(*) FROM STG_CUSTOMER GROUP BY SEGMENT;
SELECT INDUSTRY, COUNT(*) FROM STG_CUSTOMER GROUP BY INDUSTRY;
SELECT CITY, COUNT(*) FROM STG_CUSTOMER GROUP BY CITY;
SELECT STATE, COUNT(*) FROM STG_CUSTOMER GROUP BY STATE;
SELECT REGION, COUNT(*) FROM STG_CUSTOMER GROUP BY REGION;

--Chcek the NAME field format
SELECT * FROM STG_CUSTOMER WHERE NOT REGEXP_LIKE(CUSTOMER_NAME, '^[A-Z][a-z]+( [A-Z][a-z]+)*$');

--Check if number field has issue or not (PAYMENT TERMS DAYS should be 30, 45, 60)
SELECT * FROM STG_CUSTOMER WHERE VALIDATE_CONVERSION(PAYMENT_TERMS_DAYS AS NUMBER) = 0;

SELECT * FROM STG_CUSTOMER 
WHERE PAYMENT_TERMS_DAYS IS NULL 
   OR TRIM(PAYMENT_TERMS_DAYS) NOT IN ('30', '45', '60');

--CHECK if there are duplicated customer name
SELECT CUSTOMER_NAME, COUNT(*) AS NUM_ROW FROM STG_CUSTOMER GROUP BY CUSTOMER_NAME
Having COUNT(*) >1;

--CREATE CUSTOMER_CLEAN TABLE
CREATE TABLE CUSTOMER_CLEAN (
        customer_id             VARCHAR2(50),
        customer_name           VARCHAR2(300),
        segment                 VARCHAR2(200),
        industry                VARCHAR2(200),
        city                    VARCHAR2(200),
        state                   VARCHAR2(200),
        region                  VARCHAR2(200),
        payment_terms_days      NUMBER,
        
        CONSTRAINT PK_CUSTOMER_CLEAN PRIMARY KEY(customer_id));
        
--INSERT customer data to the customer_clean table
INSERT INTO CUSTOMER_CLEAN(
        customer_id,
        customer_name,
        segment,
        industry,
        city,
        state,
        region,
        payment_terms_days

)

SELECT 
        customer_id,
        customer_name,
        segment,
        industry,
        city,
        state,
        region,
        payment_terms_days
FROM STG_CUSTOMER;

SELECT * FROM CUSTOMER_CLEAN;

COMMIT;

