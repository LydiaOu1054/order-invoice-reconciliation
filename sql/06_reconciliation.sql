/*
============================================================
File: 06_reconciliation.sql
Database: Oracle Database

Purpose:
    Reconcile shipment and invoice records to identify potential invoicing discrepancies requiring further business review.

Dependencies:
    ORDER_CLEAN
    SHIPMENT_CLEAN
    INVOICE_CLEAN

Reconciliation Rules:
    REC-001: Identify shipments without corresponding invoice records.

    REC-002: Identify discrepancies between shipped and total invoiced quantities.

Assumptions:
    1. Invoicing is triggered after shipment.
    2. Partial shipments and partial invoicing are allowed.
    3. Multiple invoice lines may correspond to a single shipment line.
    4. Invoice quantities are aggregated at the shipment
       line level while invoice-level details are retained.

Limitations:
    Identified discrepancies require business confirmation
    and do not necessarily indicate billing errors.
    Quantity differences are calculated at the shipment
    line level and may repeat across invoice lines.
============================================================
*/


-- Identify delivered and in-transit shipments
-- without corresponding invoice records
SELECT 
    OC.ORDER_LINE_ID, 
    SC.SHIPMENT_LINE_ID, 
    IC.INVOICE_LINE_ID, 
    OC.ORDER_STATUS, 
    SC.SHIPMENT_STATUS, 
    OC.ORDER_QTY, 
    SC.SHIPPED_QTY, 
    IC.INVOICED_QTY, 
    'Need_To_Check_Invoice_Status' AS STATE_CHECK
FROM ORDER_CLEAN OC
INNER JOIN SHIPMENT_CLEAN SC
    ON OC.ORDER_LINE_ID = SC.ORDER_LINE_ID
LEFT JOIN INVOICE_CLEAN IC
    ON SC.SHIPMENT_LINE_ID = IC.SHIPMENT_LINE_ID
WHERE IC.INVOICE_LINE_ID IS NULL
    AND SC.SHIPMENT_STATUS IN ('Delivered', 'In Transit');

-- Identify discrepancies between shipped and invoiced quantities
WITH INVOICE_SHIPMENT_MERGE AS (
    SELECT
        IC.ORDER_LINE_ID,
        IC.SHIPMENT_LINE_ID,
        IC.INVOICE_ID,
        IC.INVOICE_LINE_ID,
        IC.INVOICED_QTY,
        SC.SHIPPED_QTY,

        SUM(IC.INVOICED_QTY) OVER (
            PARTITION BY IC.SHIPMENT_LINE_ID
        ) AS TOTAL_INVOICE_QTY

    FROM INVOICE_CLEAN IC
    INNER JOIN SHIPMENT_CLEAN SC
        ON IC.SHIPMENT_LINE_ID = SC.SHIPMENT_LINE_ID
)

SELECT 
    ORDER_LINE_ID,
    SHIPMENT_LINE_ID,
    INVOICE_ID,
    INVOICE_LINE_ID,
    INVOICED_QTY,
    SHIPPED_QTY,
    TOTAL_INVOICE_QTY,
    TOTAL_INVOICE_QTY - SHIPPED_QTY AS DIFF_QTY,
    'Need_To_Check_Invoice_QTY' AS STATE_CHECK
FROM INVOICE_SHIPMENT_MERGE
WHERE TOTAL_INVOICE_QTY <> SHIPPED_QTY
ORDER BY ORDER_LINE_ID, SHIPMENT_LINE_ID, INVOICE_LINE_ID;
