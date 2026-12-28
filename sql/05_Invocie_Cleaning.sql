/*
========================================================
File: 05_invoice_cleaning.sql
Database: Oracle Database

Purpose:
    Validate and clean raw invoice data before order-shipment-invoice reconciliation.

Source Table:
    STG_INVOICE

Target Table:
    INVOICE_CLEAN

Dependencies:
    DATA_QUALITY_LOG
    SHIPMENT_CLEAN

Data Quality Rules:
    INV-DQ-001: Exclude exact duplicate records.
    INV-DQ-002: Derive missing invoice line IDs.
    INV-DQ-003: Infer invalid shipment line IDs.

Assumptions:
    Missing invoice line IDs are derived from the observed source row ID pattern.
    Shipment line IDs are inferred using order line IDs and matching quantities when needed.
    Inferred matches require business confirmation.

Execution:
    1. Create staging and clean tables.
    2. Import the raw CSV into the staging table.
    3. Execute validation and cleaning statements.
    4. Verify record counts before committing.
========================================================
*/


--Create the raw data table for Invoice and manually import the initial data via SQL Developer
CREATE TABLE STG_INVOICE (
        source_row_id           VARCHAR2(50),
        invoice_id              VARCHAR2(50),
        invoice_line_id         VARCHAR2(50),
        shipment_line_id        VARCHAR2(50),
        order_line_id           VARCHAR2(50),
        invoice_date            VARCHAR2(50),
        due_date                VARCHAR2(50),
        invoiced_qty            VARCHAR2(50),
        invoice_unit_price_usd  VARCHAR2(50),
        invoice_amount_usd      VARCHAR2(50),
        currency                VARCHAR2(50)
);

--Create a clean `Invoice` table; remove duplicate data in the clean table, while retaining the original data in the staging (`STG`) table.
CREATE TABLE INVOICE_CLEAN (
        source_row_id           VARCHAR2(50) NOT NULL,
        invoice_id              VARCHAR2(50),
        invoice_line_id         VARCHAR2(50),
        shipment_line_id        VARCHAR2(50),
        order_line_id           VARCHAR2(50),        
        invoice_date            DATE,
        due_date                DATE,
        invoiced_qty            NUMBER,
        invoice_unit_price_usd  NUMBER,
        invoice_amount_usd      NUMBER,
        currency                VARCHAR2(50),
        
        CONSTRAINT PK_INVOICE_CLEAN PRIMARY KEY (invoice_line_id),
        CONSTRAINT UK_INVOICE_ROW_ID UNIQUE(source_row_id)
);


--Check for duplicate data; INVOICE_LINE_ID is the primary key (Duplicated data exist: DIST_ORDER_LINE_NUM is less than DIST_ROW_NUM)
SELECT COUNT(*) AS TOTAL_DATA,
       COUNT(DISTINCT TRIM(SOURCE_ROW_ID)) AS DIST_ROW_NUM,
       COUNT(DISTINCT TRIM(INVOICE_ID)) AS DIST_INVOICE_NUM,
       COUNT(DISTINCT TRIM(INVOICE_LINE_ID)) AS DIST_INVOICE_LINE_NUM
FROM STG_INVOICE;

--Check ID is NULL OR NOT(INVOICE_LINE_ID has NULL *5)
SELECT * FROM STG_INVOICE WHERE SOURCE_ROW_ID IS NULL;
SELECT * FROM STG_INVOICE WHERE INVOICE_ID IS NULL;
SELECT * FROM STG_INVOICE WHERE INVOICE_LINE_ID IS NULL;
SELECT * FROM STG_INVOICE WHERE SHIPMENT_LINE_ID IS NULL;
SELECT * FROM STG_INVOICE WHERE ORDER_LINE_ID IS NULL;

--Record NULL INVOICE_LINE_ID information into LOG Table
INSERT INTO data_quality_log(
            SOURCE_TABLE,
            SOURCE_ROW_ID,
            BUSINESS_KEY,
            RULE_ID,
            COLUMN_NAME,
            ORIGINAL_VALUE,
            CLEANED_VALUE,
            ISSUE_TYPE,
            ISSUE_DESCRIPTION,
            CLEANING_ACTION,
            RETAINED_ROW_ID,
            PROCESSED_AT
)
SELECT
    'STG_INVOICE',
    SOURCE_ROW_ID,
    'IL'||SUBSTR(SOURCE_ROW_ID,3,5),
    'INV-DQ-002',
    'INVOICE_LINE_ID',
    INVOICE_LINE_ID,
    'IL'||SUBSTR(SOURCE_ROW_ID,3,5),
    'MISSING_INVOICE_LINE_ID',
    'Does not have invoice line id',
    'GENERATE_MANUALLY_SAME_WITH_OTHER_DATA',
    NULL,
    SYSTIMESTAMP
FROM(
    SELECT * FROM STG_INVOICE WHERE INVOICE_LINE_ID IS NULL
);

SELECT * FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE = 'STG_INVOICE';

--View Duplicate Data and find duplicate data in the STG_INVOICE table
SELECT * 
FROM(
    SELECT S.* ,
        COUNT(*) OVER (PARTITION BY S.INVOICE_LINE_ID) AS NUM_DUPLICATED_LINE_ID
    FROM STG_INVOICE S)
WHERE NUM_DUPLICATED_LINE_ID > 1
AND INVOICE_LINE_ID IS NOT NULL;

--Check whether the duplicate records are truly identical across every single field

SELECT * FROM USER_TAB_COLUMNS;

WITH COLUMN_LIST AS (
    SELECT LISTAGG(COLUMN_NAME, ',') AS STG_ORDER_COLUMN
    FROM USER_TAB_COLUMNS
    WHERE TABLE_NAME = 'STG_INVOICE' 
    AND COLUMN_NAME <> 'SOURCE_ROW_ID'
)
SELECT 'SELECT * FROM(
            SELECT S.*, 
            COUNT(*) OVER (PARTITION BY S.INVOICE_LINE_ID) AS KEY_COUNT,
            COUNT(*) OVER (PARTITION BY ' || STG_ORDER_COLUMN || ') AS CONTENT_COUNT
            FROM STG_INVOICE S)
        WHERE KEY_COUNT >1
        AND KEY_COUNT = CONTENT_COUNT
        AND INVOICE_LINE_ID IS NOT NULL;' AS GENERATE_SQL
FROM COLUMN_LIST;

SELECT * FROM(
            SELECT S.*, 
            COUNT(*) OVER (PARTITION BY S.INVOICE_LINE_ID) AS KEY_COUNT,
            COUNT(*) OVER (PARTITION BY INVOICE_ID,INVOICE_LINE_ID,SHIPMENT_LINE_ID,ORDER_LINE_ID,INVOICE_DATE,DUE_DATE,INVOICED_QTY,INVOICE_UNIT_PRICE_USD,INVOICE_AMOUNT_USD,CURRENCY) AS CONTENT_COUNT
            FROM STG_INVOICE S)
        WHERE KEY_COUNT >1
        AND KEY_COUNT = CONTENT_COUNT
        AND INVOICE_LINE_ID IS NOT NULL;
        
        
--Identify the data to be deleted (filter out rows that differ from the defined ROW ID rules)
SELECT * 
FROM STG_INVOICE
WHERE SOURCE_ROW_ID IN(
    SELECT SOURCE_ROW_ID FROM(
            SELECT S.*, 
            COUNT(*) OVER (PARTITION BY S.INVOICE_LINE_ID) AS KEY_COUNT,
            COUNT(*) OVER (PARTITION BY INVOICE_ID,INVOICE_LINE_ID,SHIPMENT_LINE_ID,ORDER_LINE_ID,INVOICE_DATE,DUE_DATE,INVOICED_QTY,INVOICE_UNIT_PRICE_USD,INVOICE_AMOUNT_USD,CURRENCY) AS CONTENT_COUNT
            FROM STG_INVOICE S)
        WHERE KEY_COUNT >1
        AND KEY_COUNT = CONTENT_COUNT
        AND INVOICE_LINE_ID IS NOT NULL)
AND NOT REGEXP_LIKE(SOURCE_ROW_ID, '^IR[0-9]{5}$');

--Record the data to be deleted in the Log table
INSERT INTO data_quality_log(
            SOURCE_TABLE,
            SOURCE_ROW_ID,
            BUSINESS_KEY,
            RULE_ID,
            COLUMN_NAME,
            ORIGINAL_VALUE,
            CLEANED_VALUE,
            ISSUE_TYPE,
            ISSUE_DESCRIPTION,
            CLEANING_ACTION,
            RETAINED_ROW_ID,
            PROCESSED_AT
)
SELECT 
        'STG_INVOICE',
        SOURCE_ROW_ID,
        INVOICE_LINE_ID,
        'INV-DQ-001',
        'INVOICE_LINE_ID',
        INVOICE_LINE_ID,
        NULL,
        'EXACT_DUPLICATE',
        'Identical business fields with invalid source row ID',
        'EXCLUDE_ROW',
        RETAINED_ROW_ID,
        SYSTIMESTAMP
        
FROM(
    SELECT L.*, R. SOURCE_ROW_ID AS RETAINED_ROW_ID FROM(
    SELECT * 
    FROM STG_INVOICE
    WHERE SOURCE_ROW_ID IN(
            SELECT SOURCE_ROW_ID FROM(
                    SELECT S.*, 
                        COUNT(*) OVER (PARTITION BY S.INVOICE_LINE_ID) AS KEY_COUNT,
                        COUNT(*) OVER (PARTITION BY INVOICE_ID,INVOICE_LINE_ID,SHIPMENT_LINE_ID,ORDER_LINE_ID,INVOICE_DATE,DUE_DATE,INVOICED_QTY,INVOICE_UNIT_PRICE_USD,INVOICE_AMOUNT_USD,CURRENCY) AS CONTENT_COUNT
                    FROM STG_INVOICE S)
            WHERE KEY_COUNT >1
            AND KEY_COUNT = CONTENT_COUNT
            AND INVOICE_LINE_ID IS NOT NULL)
    AND NOT REGEXP_LIKE(SOURCE_ROW_ID, '^IR[0-9]{5}$'))L
    INNER JOIN STG_INVOICE R
    ON L.INVOICE_LINE_ID = R.INVOICE_LINE_ID
    WHERE REGEXP_LIKE(R. SOURCE_ROW_ID, '^IR[0-9]{5}$'));
    
SELECT * FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE='STG_INVOICE';

--Check each field for null values
SELECT * FROM STG_INVOICE;
SELECT COUNT(*) AS TOTAL_ROWS,
       COUNT(*) - COUNT(TRIM(INVOICE_ID)) AS INVOICE_ID_NULL ,
       COUNT(*) - COUNT(TRIM(INVOICE_LINE_ID)) AS INVOICE_LINE_ID_NULL,
       COUNT(*) - COUNT(TRIM(SHIPMENT_LINE_ID)) AS SHIPMENT_LINE_ID_NULL,
       COUNT(*) - COUNT(TRIM(ORDER_LINE_ID)) AS ORDER_LINE_ID_NULL,
       COUNT(*) - COUNT(TRIM(INVOICE_DATE)) AS INVOICE_DATE_NULL,
       COUNT(*) - COUNT(TRIM(INVOICED_QTY)) AS INVOICED_QTY_NULL,
       COUNT(*) - COUNT(TRIM(INVOICE_UNIT_PRICE_USD)) AS INVOICE_UNIT_PRICE_NULL,
       COUNT(*) - COUNT(TRIM(INVOICE_AMOUNT_USD)) AS INVOICE_AMOUNT_USD_NULL,
       COUNT(*) - COUNT(TRIM(CURRENCY)) AS CURRENCY_NULL
FROM STG_INVOICE;

--Check ID-related fields for data that does not conform to the rules (SHIPMENT_LINE_ID inconsistent *6)
SELECT * FROM STG_INVOICE;
SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(INVOICE_ID,'^INV-C[0-9]{3}-'|| REPLACE(INVOICE_DATE, '-', '') || '$');
SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(INVOICE_LINE_ID,'^IL[0-9]{5}$');
SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$');
SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(ORDER_LINE_ID,'^SO[0-9]{5}-[0-9]{2}$');

--Find the corredct SHIPMENT_LINE_ID in STG_INVOICE
SELECT L.*, SC.SHIPMENT_LINE_ID AS CORRECT_SHIPMENT_LINE_ID,SC.SHIPPED_QTY FROM(
    SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$'))L
LEFT JOIN SHIPMENT_CLEAN SC
ON L.ORDER_LINE_ID = SC.ORDER_LINE_ID
AND L.INVOICED_QTY = SC.SHIPPED_QTY;

--Record the data to be deleted in the Log table
INSERT INTO data_quality_log(
            SOURCE_TABLE,
            SOURCE_ROW_ID,
            BUSINESS_KEY,
            RULE_ID,
            COLUMN_NAME,
            ORIGINAL_VALUE,
            CLEANED_VALUE,
            ISSUE_TYPE,
            ISSUE_DESCRIPTION,
            CLEANING_ACTION,
            RETAINED_ROW_ID,
            PROCESSED_AT
)
SELECT 
    'STG_INVOICE',
    SOURCE_ROW_ID,
    INVOICE_LINE_ID,
    'INV-DQ-003',
    'SHIPMENT_LINE_ID',
    SHIPMENT_LINE_ID,
    CORRECT_SHIPMENT_LINE_ID,
    'INVALID_SHIPMENT_LINE_ID',
    'Shipment line ID inferred from a unique match on order line ID and quantity.',
    'INFER_FROM_ORDER_LINE_AND_QTY',
    NULL,
    SYSTIMESTAMP
FROM(
    SELECT L.*, SC.SHIPMENT_LINE_ID AS CORRECT_SHIPMENT_LINE_ID,SC.SHIPPED_QTY 
    FROM(
        SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$'))L
    LEFT JOIN SHIPMENT_CLEAN SC
    ON L.ORDER_LINE_ID = SC.ORDER_LINE_ID
    AND L.INVOICED_QTY = SC.SHIPPED_QTY
);

SELECT * FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE = 'STG_INVOICE';


--Check date format
SELECt * FROM STG_INVOICE;
SELECT * FROM STG_INVOICE WHERE VALIDATE_CONVERSION(INVOICE_DATE AS DATE, 'FXYYYY-MM-DD') = 0;
SELECT * FROM STG_INVOICE WHERE VALIDATE_CONVERSION(DUE_DATE AS DATE, 'FXYYYY-MM-DD') = 0;

--Check NUMBER format
SELECT * FROM STG_INVOICE WHERE VALIDATE_CONVERSION(INVOICED_QTY AS NUMBER)=0;
SELECT * FROM STG_INVOICE WHERE VALIDATE_CONVERSION(INVOICE_UNIT_PRICE_USD AS NUMBER)=0;
SELECT * FROM STG_INVOICE WHERE VALIDATE_CONVERSION(INVOICE_AMOUNT_USD AS NUMBER)=0;

--Check for spelling and capitalization differences
SELECT Currency ,COUNT(*) FROM STG_INVOICE GROUP BY CURRENCY;

--Record clean data to Invoice clean table
INSERT INTO invoice_clean(
            source_row_id,          
            invoice_id,            
            invoice_line_id,        
            shipment_line_id,      
            order_line_id,             
            invoice_date,           
            due_date,               
            invoiced_qty,            
            invoice_unit_price_usd,  
            invoice_amount_usd,      
            currency        
)
SELECT 
    SOURCE_ROW_ID,
    INVOICE_ID,
    COALESCE (CLEANED_INVOICE_LINE_ID, INVOICE_LINE_ID) AS INVOICE_LINE_ID,
    COALESCE (CLEANED_SHIPMENT_LINE_ID, SHIPMENT_LINE_ID) AS SHIPMENT_LINE_ID,
    ORDER_LINE_ID,
    TO_DATE(INVOICE_DATE,'FXYYYY-MM-DD'),
    TO_DATE(DUE_DATE,'FXYYYY-MM-DD'),
    TO_NUMBER(INVOICED_QTY),
    TO_NUMBER(INVOICE_UNIT_PRICE_USD),
    TO_NUMBER(INVOICE_AMOUNT_USD),
    CURRENCY    

FROM(
    SELECT SI.*, DQL1.CLEANED_VALUE AS CLEANED_INVOICE_LINE_ID, DQL2.CLEANED_VALUE AS CLEANED_SHIPMENT_LINE_ID, DQL3.ISSUE_TYPE
    FROM STG_INVOICE SI
    LEFT JOIN DATA_QUALITY_LOG DQL1
    ON SI.SOURCE_ROW_ID = DQL1.SOURCE_ROW_ID
    AND DQL1.COLUMN_NAME='INVOICE_LINE_ID'
    LEFT JOIN DATA_QUALITY_LOG DQL2
    ON SI.SOURCE_ROW_ID = DQL2.SOURCE_ROW_ID 
    AND DQL2.COLUMN_NAME='SHIPMENT_LINE_ID'
    LEFT JOIN DATA_QUALITY_LOG DQL3
    ON SI.SOURCE_ROW_ID = DQL3.SOURCE_ROW_ID 
    AND DQL3.ISSUE_TYPE='EXACT_DUPLICATE'
    WHERE DQL3.ISSUE_TYPE IS NULL);
    
SELECT * FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE = 'STG_INVOICE';

--Check the data 
SELECT 'CLEAN' AS DATA_CATEGORY, COUNT(*) AS NUM_DATA FROM INVOICE_CLEAN
UNION
SELECT 'EXCLUDED' AS DATA_CATEGORY, COUNT(DISTINCT SOURCE_ROW_ID) AS NUM_DATA FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE = 'STG_INVOICE' AND CLEANING_ACTION = 'EXCLUDE_ROW'
UNION
SELECT 'RAW', COUNT(*) AS NUM_DATA FROM STG_INVOICE;

SELECT * FROM INVOICE_CLEAN WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$');
SELECT * FROM INVOICE_CLEAN WHERE INVOICE_LINE_ID IS NULL OR NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$');
SELECT * FROM STG_INVOICE WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$');

SELECT DISTINCT SI.*, R.SHIPPED_QTY, R.SHIPMENT_LINE_ID
FROM STG_INVOICE SI
INNER JOIN (
SELECT * FROM SHIPMENT_CLEAN WHERE ORDER_LINE_ID IN (
    SELECT ORDER_LINE_ID FROM STG_INVOICE WHERE NOT REGEXP_LIKE(SHIPMENT_LINE_ID,'^SL[0-9]{5}$')))R
ON SI.ORDER_LINE_ID = R.ORDER_LINE_ID
WHERE SI.SHIPMENT_LINE_ID <> R.SHIPMENT_LINE_ID
AND NOT REGEXP_LIKE(SI.SHIPMENT_LINE_ID,'^SL[0-9]{5}$')
ORDER BY INVOICE_LINE_ID;

COMMIT;
