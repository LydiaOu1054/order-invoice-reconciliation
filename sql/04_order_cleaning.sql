/*
========================================================
File: 04_order_cleaning.sql
Database: Oracle Database

Purpose:
    Validate and clean raw order data before order-shipment-invoice reconciliation.

Source Table:
    STG_ORDER

Target Table:
    ORDER_CLEAN

Dependencies:
    DATA_QUALITY_LOG
    CUSTOMER_CLEAN

Data Quality Rules:
    ORD-DQ-001:Inconsistent date format
    ORD-DQ-002:Extra whitespace
    ORD-DQ-003: Inconsistent customer name
    ORD-DQ-004:Inconsistent order status
    ORD-DQ-005:Exact duplicate order
    ORD-DQ-007:Invalid calendar date
    ORD-DQ-008:Invalid date without reference
    ORD-DQ-009:Missing customer ID


Assumptions:
    Inferred matches require business confirmation.
    The data formats should be the same as most of the data or from the source table (customer table or product table)
    Date format should be YYYY-MM-DD.
    If the order date is invalid, it should be retrieved from other information within the same order, or calculated based on the customer's and product's historical orders 
    (by determining the average interval between the "requested shipment date" and the "order date," and then back-calculating the order date)

Execution:
    1. Create staging and clean tables.
    2. Import the raw CSV into the staging table.
    3. Execute validation and cleaning statements.
    4. Verify record counts before committing.
========================================================
*/



--Create the raw data table for ORDER and manually import the initial data via SQL Developer
CREATE TABLE STG_ORDER (
        source_row_id           VARCHAR2(50),
        order_id                VARCHAR2(50),
        order_line_id           VARCHAR2(50),
        order_date              VARCHAR2(50),
        requested_ship_date     VARCHAR2(50),
        customer_id             VARCHAR2(50),
        customer_name           VARCHAR2(500),
        product_id              VARCHAR2(50),
        order_qty               VARCHAR2(50),
        unit_price_usd          VARCHAR2(50),
        unit_cost_usd           VARCHAR2(50),
        order_status            VARCHAR2(200),
        sales_channel           VARCHAR2(200),
        currency                VARCHAR2(50)

);

SELECT * FROM STG_ORDER;

--Check for duplicate data; ORDER_LINE_ID is the primary key.
SELECT COUNT(*) AS TOTAL_DATA,
       COUNT(DISTINCT TRIM(SOURCE_ROW_ID)) AS DIST_ROW_NUM,
       COUNT(DISTINCT TRIM(ORDER_ID)) AS DIST_ORDER_NUM,
       COUNT(DISTINCT TRIM(ORDER_LINE_ID)) AS DIST_ORDER_LINE_NUM
FROM STG_ORDER;

--View Duplicate Data and find duplicate data in the STG_ORDER table
SELECT *
FROM (
SELECT S.*,
       COUNT(*) OVER( PARTITION BY ORDER_LINE_ID) AS DIST_ORDER_LINE_NU
FROM stg_order S)
WHERE DIST_ORDER_LINE_NU >1;

--Check whether the duplicate records are truly identical across every single field
SELECT * FROM USER_TAB_COLUMNS;

WITH COLUMN_LIST AS(
        SELECT LISTAGG(COLUMN_NAME, ',') AS STG_ORDER_COLUMN
        FROM USER_TAB_COLUMNS
        WHERE TABLE_NAME ='STG_ORDER'
        AND COLUMN_NAME <> 'SOURCE_ROW_ID'
)
SELECT 'SELECT * FROM(
        SELECT S.*,
        COUNT(*) OVER (PARTITION BY S.ORDER_LINE_ID) AS KEY_COUNT,
        COUNT(*) OVER (PARTITION BY ' || STG_ORDER_COLUMN || ') AS CONTENT_COUNT
        FROM STG_ORDER S)
        WHERE KEY_COUNT > 1;' AS GENERATE_SQL
FROM COLUMN_LIST;

SELECT * 
FROM(
    SELECT S.*,
        COUNT(*) OVER (PARTITION BY S.ORDER_LINE_ID) AS KEY_COUNT,
        COUNT(*) OVER (PARTITION BY PRODUCT_ID,ORDER_QTY,UNIT_PRICE_USD,UNIT_COST_USD,ORDER_STATUS,SALES_CHANNEL,CURRENCY,ORDER_ID,ORDER_LINE_ID,ORDER_DATE,REQUESTED_SHIP_DATE,CUSTOMER_ID,CUSTOMER_NAME) AS CONTENT_COUNT
    FROM STG_ORDER S)
WHERE KEY_COUNT > 1;

--Identify the data to be deleted (filter out rows that differ from the defined ROW ID rules). 
SELECT * FROM STG_ORDER
WHERE SOURCE_ROW_ID IN (
        SELECT SOURCE_ROW_ID FROM(
                        SELECT S.*,
                        COUNT(*) OVER (PARTITION BY S.ORDER_LINE_ID) AS KEY_COUNT,
                        COUNT(*) OVER (PARTITION BY PRODUCT_ID,ORDER_QTY,UNIT_PRICE_USD,UNIT_COST_USD,ORDER_STATUS,SALES_CHANNEL,CURRENCY,ORDER_ID,ORDER_LINE_ID,ORDER_DATE,REQUESTED_SHIP_DATE,CUSTOMER_ID,CUSTOMER_NAME) AS CONTENT_COUNT
                        FROM STG_ORDER S)
                        WHERE KEY_COUNT > 1)
AND NOT REGEXP_LIKE(SOURCE_ROW_ID, '^OR[0-9]{5}$');
                        
--Create a clean `ORDER` table; remove duplicate data in the clean table, while retaining the original data in the staging (`STG`) table.
CREATE TABLE ORDER_CLEAN (
        source_row_id           VARCHAR2(50) NOT NULL,
        order_id                VARCHAR2(50),
        order_line_id           VARCHAR2(50),
        order_date              DATE,
        requested_ship_date     DATE,
        customer_id             VARCHAR2(50),
        customer_name           VARCHAR2(500),
        product_id              VARCHAR2(50),
        order_qty               NUMBER,
        unit_price_usd          NUMBER,
        unit_cost_usd           NUMBER,
        order_status            VARCHAR2(200),
        sales_channel           VARCHAR2(200),
        currency                VARCHAR2(50),
        
        CONSTRAINT PK_ORDRER_CLEAN PRIMARY KEY (order_line_id),
        CONSTRAINT UK_ORDRER_ROW_ID UNIQUE(source_row_id)
);

SELECT * FROM ORDER_CLEAN;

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
        'STG_ORDER',
        SOURCE_ROW_ID,
        ORDER_LINE_ID,
        'ORD-DQ-005',
        'ORDER_LINE_ID',
        ORDER_LINE_ID,
        NULL,
        'EXACT_DUPLICATE',
        'Identical business fields with invalid source row ID',
        'EXCLUDE_ROW',
        RETAINED_ROW_ID,
        SYSTIMESTAMP
        
FROM(   SELECT L.SOURCE_ROW_ID, L.ORDER_LINE_ID, R.SOURCE_ROW_ID AS RETAINED_ROW_ID
        FROM(
        SELECT *
        FROM stg_order
        WHERE SOURCE_ROW_ID IN (
                        SELECT SOURCE_ROW_ID FROM(
                                SELECT S.*,
                                COUNT(*) OVER (PARTITION BY S.ORDER_LINE_ID) AS KEY_COUNT,
                                COUNT(*) OVER (PARTITION BY PRODUCT_ID,ORDER_QTY,UNIT_PRICE_USD,UNIT_COST_USD,ORDER_STATUS,SALES_CHANNEL,CURRENCY,ORDER_ID,ORDER_LINE_ID,ORDER_DATE,REQUESTED_SHIP_DATE,CUSTOMER_ID,CUSTOMER_NAME) AS CONTENT_COUNT
                                FROM STG_ORDER S)
                        WHERE KEY_COUNT > 1
                        AND KEY_COUNT = CONTENT_COUNT)
        AND NOT REGEXP_LIKE(SOURCE_ROW_ID, '^OR[0-9]{5}$'))L
        INNER JOIN STG_ORDER R
        ON L.ORDER_LINE_ID = R.ORDER_LINE_ID
        WHERE REGEXP_LIKE(R.SOURCE_ROW_ID, '^OR[0-9]{5}$'));

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;

--Check each field for null values (Missing customer ID but has cuatomer name *8)
SELECT * FROM STG_ORDER;
SELECT COUNT(*) AS TOTAL_ROWS,
       COUNT(*) - COUNT(TRIM(ORDER_ID)) AS ORDER_ID_NULL ,
       COUNT(*) - COUNT(TRIM(ORDER_LINE_ID)) AS ORDER_LINE_ID_NULL,
       COUNT(*) - COUNT(TRIM(ORDER_DATE)) AS ORDER_DATE_NULL,
       COUNT(*) - COUNT(TRIM(REQUESTED_SHIP_DATE)) AS REQUESTED_SHIP_DATE_NULL,
       COUNT(*) - COUNT(TRIM(CUSTOMER_ID)) AS CUSTOMER_ID_NULL,
       COUNT(*) - COUNT(TRIM(CUSTOMER_NAME)) AS CUSTOMER_NAME_NULL,
       COUNT(*) - COUNT(TRIM(PRODUCT_ID)) AS PRODUCT_ID_NULL,
       COUNT(*) - COUNT(TRIM(ORDER_QTY)) AS ORDER_QTY_NULL,
       COUNT(*) - COUNT(TRIM(UNIT_PRICE_USD)) AS UNIT_PRICE_USD_NULL,
       COUNT(*) - COUNT(TRIM(UNIT_COST_USD)) AS UNIT_COST_USD_NULL,
       COUNT(*) - COUNT(TRIM(ORDER_STATUS)) AS ORDER_STATUS_NULL,
       COUNT(*) - COUNT(TRIM(SALES_CHANNEL)) AS SALES_CHANNEL_NULL,
       COUNT(*) - COUNT(TRIM(CURRENCY)) AS CURRENCY_NULL
FROM STG_ORDER;

--Check ID-related fields for data that does not conform to the rules (PRODUCT_ID NEED TRIM*6)
SELECT * FROM STG_ORDER WHERE NOT REGEXP_LIKE(PRODUCT_ID, '^P[0-9]{3}$');
SELECT * FROM STG_ORDER WHERE NOT REGEXP_LIKE(CUSTOMER_ID, '^C[0-9]{3}$');
SELECT * FROM STG_ORDER WHERE NOT REGEXP_LIKE(ORDER_LINE_ID, '^SO[0-9]{5}-[0-9]{2}$');
SELECT * FROM STG_ORDER WHERE NOT REGEXP_LIKE(ORDER_ID, '^SO[0-9]{5}$');
SELECT * FROM STG_ORDER WHERE NOT REGEXP_LIKE(SOURCE_ROW_ID, '^OR[0-9]{5}$');

--Record PRODUCT_ID adjustment infor into LOG table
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-002',
    'PRODUCT_ID',
    PRODUCT_ID,
    TRIM(PRODUCT_ID),
    'EXTRA_WHITESPACE',
    'Value contains whitespace in the beginning or in the end',
    'REMOVE_WHITESPACE',
    NULL,
    SYSTIMESTAMP
FROM
(SELECT * FROM stg_order WHERE NOT REGEXP_LIKE(PRODUCT_ID, '^P[0-9]{3}$')); 

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;

--Check for spelling and capitalization differences (Customer name need trim,and need to organize the capital form; ORDER STATUS need to organize the capital form)
SELECT CUSTOMER_NAME, COUNT(*) FROM STG_ORDER GROUP BY CUSTOMER_NAME;
SELECT ORDER_STATUS, COUNT(*) FROM STG_ORDER GROUP BY ORDER_STATUS;
SELECT SALES_CHANNEL, COUNT(*) FROM STG_ORDER GROUP BY SALES_CHANNEL;
SELECT CURRENCY, COUNT(*) FROM STG_ORDER GROUP BY CURRENCY;

--Check whether the customer name can modify at the same time
SELECT CUSTOMER_ID, CUSTOMER_NAME, COUNT(*)
FROM STG_ORDER 
WHERE NOT REGEXP_LIKE(CUSTOMER_NAME, '^[A-Z][a-z]+( [A-Z][a-z]+)*$')
AND REGEXP_LIKE(SOURCE_ROW_ID, 'OR[0-9]{5}')
GROUP BY CUSTOMER_ID, CUSTOMER_NAME
ORDER BY CUSTOMER_ID;


--Record Customer name adjustment infor into DATA_QUALITY_LOG table (TRIM CUSTOMER + CPITALIZE CUSTOMER_NAME)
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-003',
    'CUSTOMER_NAME',
    CUSTOMER_NAME,
    INITCAP(TRIM(CUSTOMER_NAME)),
    'INVALID_NAME_FORMAT',
    'Customer name does not conform to the standard naming format',
    'STANDARDIZE_NAME',
    NULL,
    SYSTIMESTAMP
FROM(
SELECT *
FROM STG_ORDER 
WHERE NOT REGEXP_LIKE(CUSTOMER_NAME, '^[A-Z][a-z]+( [A-Z][a-z]+)*$')
AND REGEXP_LIKE(SOURCE_ROW_ID, 'OR[0-9]{5}'));

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;


--Find the ORDER STATUS that doesn't conform to the naming rule
SELECT ORDER_STATUS, COUNT(*)
FROM STG_ORDER 
WHERE NOT REGEXP_LIKE(ORDER_STATUS, '^[A-Z][a-z]+( [A-Z][a-z]+)*$')
AND REGEXP_LIKE(SOURCE_ROW_ID, 'OR[0-9]{5}')
GROUP BY ORDER_STATUS;

--Record ORDER STATUS adjustment infor into DATA_QUALITY_LOG table (CPITALIZE ORDER STATUS)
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-004',
    'ORDER_STATUS',
    ORDER_STATUS,
    INITCAP(TRIM(ORDER_STATUS)),
    'INVALID_NAME_FORMAT',
    'Order status does not conform to the standard naming format',
    'STANDARDIZE_NAME',
    NULL,
    SYSTIMESTAMP
FROM(
SELECT *
FROM STG_ORDER 
WHERE NOT REGEXP_LIKE(ORDER_STATUS, '^[A-Z][a-z]+( [A-Z][a-z]+)*$')
AND REGEXP_LIKE(SOURCE_ROW_ID, 'OR[0-9]{5}'));

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;


--Check date format (ORDER DATE format error and formant inconsisntant*16)
SELECT * FROM STG_ORDER;

SELECT * FROM STG_ORDER
WHERE ORDER_DATE IS NOT NULL
AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0;

SELECT * FROM STG_ORDER
WHERE REQUESTED_SHIP_DATE IS NOT NULL
AND VALIDATE_CONVERSION(REQUESTED_SHIP_DATE AS DATE, 'FXYYYY-MM-DD') = 0;

--Check how many incorrect format of the order date (12 data is in format XX/XX/XXXX)
SELECT REGEXP_REPLACE(ORDER_DATE, '[0-9]','X') AS DATE_FORMAT,
       COUNT(*)
FROM STG_ORDER
GROUP BY REGEXP_REPLACE(ORDER_DATE, '[0-9]','X');

--Check the other incoorect order (ORDER DATE has incorrect date 2026-02-30 *4)
SELECT * FROM STG_ORDER
WHERE ORDER_DATE IS NOT NULL
AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
AND NOT REGEXP_LIKE(ORDER_DATE,'^\d{2}/\d{2}/\d{4}$');

SELECT *  FROM STG_ORDER
WHERE ORDER_ID IN (
    SELECT ORDER_ID FROM STG_ORDER
    WHERE ORDER_DATE IS NOT NULL
    AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
    AND NOT REGEXP_LIKE(ORDER_DATE,'^\d{2}/\d{2}/\d{4}$')
);

--Check if there are multiple data in a order id (ONLY SO00617 has only 1 ORDER ID )
SELECT ORDER_ID, COUNT(*) 
FROM(
        SELECT *  FROM STG_ORDER
        WHERE ORDER_ID IN (
                SELECT ORDER_ID FROM STG_ORDER
                WHERE ORDER_DATE IS NOT NULL
                AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
                AND NOT REGEXP_LIKE(ORDER_DATE,'^\d{2}/\d{2}/\d{4}$')))
GROUP BY ORDER_ID;

--Check if the date has format like DD/MM/YYYY (Date format profiling results: 12 records match the XX/XX/XXXX pattern. 6 records are valid only in MM/DD/YYYY format.6 records are valid in both MM/DD/YYYY and DD/MM/YYYY. No records are valid exclusively in DD/MM/YYYY.
-- Assumption: All slash-separated dates use MM/DD/YYYY.)
WITH DATE_CHECK AS (
    SELECT ORDER_DATE,
           VALIDATE_CONVERSION(
               ORDER_DATE AS DATE, 'FXMM/DD/YYYY'
           ) AS VALID_MDY,
           VALIDATE_CONVERSION(
               ORDER_DATE AS DATE, 'FXDD/MM/YYYY'
           ) AS VALID_DMY
    FROM STG_ORDER
    WHERE REGEXP_LIKE(
        ORDER_DATE, '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
    )
)
SELECT VALID_MDY,
       VALID_DMY,
       COUNT(*) AS RECORD_COUNT
FROM DATE_CHECK
GROUP BY VALID_MDY, VALID_DMY;


--Record ORDER_DATE adjustment infor into DATA_QUALITY_LOG table (05/16/2025 --> 2025-05-16)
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-001',
    'ORDER_DATE',
    ORDER_DATE,
    SUBSTR(ORDER_DATE, 7,4)||'-'||SUBSTR(ORDER_DATE, 1,2)||'-'||SUBSTR(ORDER_DATE, 4,2),
    'NON_STANDARD_DATE_FORMAT',
    'Non-standard date format; MM/DD/YYYY assumed based on data profiling',
    'STANDARDIZE_DATE_FORMAT',
    NULL,
    SYSTIMESTAMP

FROM(
    SELECT * FROM STG_ORDER
    WHERE ORDER_DATE IS NOT NULL
    AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
    AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXMM/DD/YYYY') = 1
    AND REGEXP_LIKE(ORDER_DATE,'^(0[1-9]|1[0-2])/(0[1-9]|[12]\d|3[01])/\d{4}$')
);

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;

--Record ORDER_DATE adjustment infor into DATA_QUALITY_LOG table (2/30 is not exist, but has mutiple order_lin_id)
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-007',
    'ORDER_DATE',
    ORDER_DATE,
    CORRECT_ORDER_DATE,
    'NON_EXIST_DATE',
    'Not exist date: 2/30 does not exist with refering data',
    'FIND_THE_RIGHT_DATE_FROM_OTHER_ORDER_LINE',
    NULL,
    SYSTIMESTAMP

FROM(
    SELECT DISTINCT L.*, R.ORDER_DATE AS CORRECT_ORDER_DATE 
    FROM(
        SELECT S.*,
            COUNT(*) OVER (PARTITION BY S.ORDER_ID) AS NUM_ORDER_ID 
        FROM STG_ORDER S
        WHERE ORDER_ID IN (
                SELECT ORDER_ID 
                FROM STG_ORDER
                WHERE ORDER_DATE IS NOT NULL
                AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
                AND NOT REGEXP_LIKE(ORDER_DATE,'^\d{2}/\d{2}/\d{4}$'))) L
    INNER JOIN STG_ORDER R
    ON L.ORDER_ID = R.ORDER_ID
    WHERE L.NUM_ORDER_ID >1
    AND L.ORDER_DATE <> R.ORDER_DATE
    AND NOT REGEXP_LIKE(R.ORDER_DATE, '-02-30$')
);

SELECT * FROM data_quality_log WHERE SOURCE_TABLE = 'STG_ORDER' ORDER BY LOG_ID;


--Record ORDER_DATE adjustment infor into DATA_QUALITY_LOG table (2/30 is not exist, but has only order_lin_id)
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
    'STG_ORDER',
    SOURCE_ROW_ID,
    ORDER_LINE_ID,
    'ORD-DQ-008',
    'ORDER_DATE',
    ORDER_DATE,
    TO_CHAR(TO_DATE(REQUESTED_SHIP_DATE,'FXYYYY-MM-DD')-ROUND(AVG_DURATION),'YYYY-MM-DD'),
    'NON_EXIST_DATE',
    'Not exist date: 2/30 does not exist without refering data',
    'CALCULATE_THE_AVERAGE_PERIOD_FROM_SAME_CUSTOMER_AND_PRODUCT',
    NULL,
    SYSTIMESTAMP

FROM(
    SELECT DISTINCT L.*, R.AVG_DURATION FROM STG_ORDER L
    INNER JOIN (
        SELECT DISTINCT S.CUSTOMER_ID, S.PRODUCT_ID, AVG(TO_DATE(S.REQUESTED_SHIP_DATE,'FXYYYY-MM-DD') - TO_DATE(S.ORDER_DATE,'FXYYYY-MM-DD')) OVER (PARTITION BY TRIM(S.CUSTOMER_ID), TRIM(S.PRODUCT_ID)) AS AVG_DURATION 
        FROM STG_ORDER S
        WHERE VALIDATE_CONVERSION(S.ORDER_DATE AS DATE, 'FXYYYY-MM-DD')=1
        AND NOT REGEXP_LIKE(S.ORDER_DATE, '-02-30$')) R
    ON L.CUSTOMER_ID = R.CUSTOMER_ID
    AND L.PRODUCT_ID = R.PRODUCT_ID 
    WHERE L.ORDER_ID IN(
        SELECT ORDER_ID
        FROM(
            SELECT *
            FROM(
                SELECT ORDER_ID, COUNT(*) AS NUM_ORDER_ID
                FROM(
                    SELECT *  FROM STG_ORDER
                    WHERE ORDER_ID IN (
                    SELECT ORDER_ID FROM STG_ORDER
                    WHERE ORDER_DATE IS NOT NULL
                    AND VALIDATE_CONVERSION(ORDER_DATE AS DATE, 'FXYYYY-MM-DD') = 0
                    AND NOT REGEXP_LIKE(ORDER_DATE,'^\d{2}/\d{2}/\d{4}$')))
                GROUP BY ORDER_ID))
            WHERE NUM_ORDER_ID =1)
);

SELECT * FROM DATA_QUALITY_LOG WHERE COLUMN_NAME = 'ORDER_DATE' ORDER BY LOG_ID;


--Check the format of ORDER_QTY
SELECT * FROM STG_ORDER
WHERE ORDER_QTY IS NOT NULL
AND VALIDATE_CONVERSION (ORDER_QTY AS NUMBER)=0;

SELECT * FROM STG_ORDER
WHERE UNIT_PRICE_USD IS NOT NULL
AND VALIDATE_CONVERSION (UNIT_PRICE_USD AS NUMBER)=0;

SELECT * FROM STG_ORDER
WHERE UNIT_COST_USD IS NOT NULL
AND VALIDATE_CONVERSION (UNIT_COST_USD AS NUMBER)=0;

--Update clean Method
INSERT INTO ORDER_CLEAN(
            source_row_id,           
            order_id,               
            order_line_id,           
            order_date,             
            requested_ship_date,     
            customer_id,            
            customer_name,           
            product_id,              
            order_qty,              
            unit_price_usd,         
            unit_cost_usd,          
            order_status,           
            sales_channel,           
            currency                
)

SELECT 
    S.source_row_id,           
    S.order_id,               
    S.order_line_id,           
    COALESCE(TO_DATE(D1.CLEANED_VALUE, 'FXYYYY-MM-DD'), TO_DATE(S.ORDER_DATE, 'FXYYYY-MM-DD')) AS ORDER_DATE,             
    TO_DATE (S.requested_ship_date,'FXYYYY-MM-DD') AS REQUESTED_SHIP_DATE,               
    S.customer_id,            
    INITCAP(TRIM(S.customer_name)) AS CUSTOMER_NAME,           
    TRIM(S.PRODUCT_ID) AS PRODUCT_ID,              
    TO_NUMBER(S.order_qty) AS ORDER_QTY,              
    TO_NUMBER(S.unit_price_usd) AS UNIT_PRICE_USD,         
    TO_NUMBER(S.unit_cost_usd) AS UNIT_COST_USD,          
    INITCAP(TRIM(S.ORDER_STATUS)) AS ORDER_STATUS,           
    S.sales_channel,           
    S.currency
    
FROM STG_ORDER S
LEFT JOIN DATA_QUALITY_LOG D1
    ON S.SOURCE_ROW_ID = D1.SOURCE_ROW_ID
    AND D1.SOURCE_TABLE = 'STG_ORDER'
    AND D1.COLUMN_NAME = 'ORDER_DATE'
WHERE NOT EXISTS(
    SELECT 1
    FROM DATA_QUALITY_LOG L
    WHERE L.SOURCE_TABLE = 'STG_ORDER'
    AND L.SOURCE_ROW_ID = S.SOURCE_ROW_ID
    AND L.CLEANING_ACTION = 'EXCLUDE_ROW');

SELECT * FROM ORDER_CLEAN;

--Check the data 
SELECT 'CLEAN' AS DATA_CATEGORY, COUNT(*) AS NUM_DATA FROM ORDER_CLEAN
UNION
SELECT 'Need to be removed in Log', COUNT(*) AS NUM_DATA FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE ='STG_ORDER' AND CLEANED_VALUE IS NULL
UNION 
SELECT 'RAW', COUNT(*) AS NUM_DATA FROM STG_ORDER;

SELECT * FROM DATA_QUALITY_LOG WHERE SOURCE_TABLE = 'STG_ORDER';
--Find the data lack customer ID and update the information into LOG table
SELECT * FROM ORDER_CLEAN WHERE CUSTOMER_ID IS NULL;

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
        'STG_ORDER',
        SOURCE_ROW_ID,
        ORDER_LINE_ID,
        'ORD-DQ-009',
        'CUSTOMER_ID',
        NULL,
        CUSTOMER_ID_CHECK,
        'MISSED_CUSTOMER_ID',
        'Has customer name but missed the customer ID',
        'MAP_THE_INFORMATION_FROM_OTHER_TABLE',
        NULL,
        SYSTIMESTAMP
        
FROM(
        SELECT OC.*, CC.CUSTOMER_ID AS CUSTOMER_ID_CHECK FROM ORDER_CLEAN OC
        LEFT JOIN CUSTOMER_CLEAN CC
        ON OC.CUSTOMER_NAME = CC.CUSTOMER_NAME
        WHERE OC.CUSTOMER_ID IS NULL);
                        
SELECT * FROM DATA_QUALITY_LOG WHERE COLUMN_NAME = 'CUSTOMER_ID';


--Update the lack customer ID into the ORDER_CLEAN table

UPDATE ORDER_CLEAN OC
SET OC.CUSTOMER_ID = (
SELECT DQL.CLEANED_VALUE
FROM DATA_QUALITY_LOG DQL
WHERE DQL.SOURCE_TABLE = 'STG_ORDER'
AND DQL.COLUMN_NAME ='CUSTOMER_ID'
AND DQL.SOURCE_ROW_ID = OC.SOURCE_ROW_ID)
WHERE OC.SOURCE_ROW_ID IN(
    SELECT RDQL.SOURCE_ROW_ID
    FROM DATA_QUALITY_LOG RDQL
    WHERE RDQL.SOURCE_TABLE = 'STG_ORDER'
    AND RDQL.COLUMN_NAME = 'CUSTOMER_ID'
    AND RDQL.SOURCE_ROW_ID = OC.SOURCE_ROW_ID);
                                                              

SELECT * FROM ORDER_CLEAN WHERE CUSTOMER_ID IS NULL;

SELECT COUNT(*) FROM ORDER_CLEAN;

--Final Check
SELECT COUNT(*) AS NUM_CLEAN_DATA FROM ORDER_CLEAN;

SELECT * FROM ORDER_CLEAN WHERE CUSTOMER_ID IS NULL;

SELECT * FROM ORDER_CLEAN WHERE ORDER_DATE;

COMMIT;
