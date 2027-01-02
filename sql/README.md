# Oracle SQL Data Validation and Cleaning

# Oracle SQL Data Validation, Cleaning and Reconciliation

## 1. Overview

This folder contains Oracle SQL scripts for profiling, validating, cleaning, and reconciling synthetic customer, product, order, shipment, and invoice data.

The objective is to prepare consistent and traceable datasets, identify potential invoicing discrepancies, and support transaction reviews by sales and accounting teams.

The scripts cover data preparation, data quality management, and shipment-to-invoice reconciliation.

## 2. Database Environment

- Database: Oracle Database
- Development Tool: Oracle SQL Developer
- Source Format: CSV
- Language: Oracle SQL

## 3. Data Architecture

The data preparation process consists of three components.

| Component | Purpose |
|-----------|---------|
| Staging Tables (STG) | Preserve original source data before transformation |
| Clean Tables (CLEAN) | Store validated, standardized, and type-converted records |
| Data Quality Log | Document identified issues, corrections, and excluded records |

### Table Mapping

| Dataset | Staging Table | Clean Table | Primary Key |
|---------|---------------|-------------|-------------|
| Customer | STG_CUSTOMER | CUSTOMER_CLEAN | CUSTOMER_ID |
| Product | STG_PRODUCT | PRODUCT_CLEAN | PRODUCT_ID |
| Shipment | STG_SHIPMENT | SHIPMENT_CLEAN | SHIPMENT_LINE_ID |
| Order | STG_ORDER | ORDER_CLEAN | ORDER_LINE_ID |
| Invoice | STG_INVOICE | INVOICE_CLEAN | INVOICE_LINE_ID |

Primary key constraints are applied to clean tables. 
Staging tables retain original records, including duplicates and invalid values, for investigation and traceability.

### Data Preparation Workflow

```text
Raw CSV Files
      |
      v
Staging Tables (VARCHAR2)
      |
      v
Data Profiling and Validation
      |
      v
Data Cleaning Decisions ------> DATA_QUALITY_LOG
      |                              |
      v                              |
Data Transformation <----------------+
      |
      v
Clean Tables (DATE / NUMBER / VARCHAR2)
      |
      v
Post-Cleaning Validation
      |
      v
Shipment-to-Invoice Reconciliation
      |
      v
Exception Identification
      |
      v
Business Review
```

## 4. Script Execution Order

| Sequence | Script | Description |
|----------|--------|-------------|
| 00 | [Create Data Quality Log](00_create_data_quality_log.sql) | Create the shared data quality log table |
| 01 | [Customer Cleaning](01_customer_cleaning.sql) | Validate customer master data |
| 02 | [Product Cleaning](02_product_cleaning.sql) | Validate product master data |
| 03 | [Shipment Cleaning](03_shipment_cleaning.sql) | Identify and exclude duplicate shipment records |
| 04 | [Order Cleaning](04_order_cleaning.sql) | Correct date inconsistencies, standardize values, and resolve missing customer IDs |
| 05 | [Invoice Cleaning](05_invoice_cleaning.sql) | Resolve missing identifiers, investigate invalid shipment references, and exclude duplicates |
| 06 | [Reconciliation](06_reconciliation.sql) | Identify unmatched shipments and invoicing quantity discrepancies |

### Execution Instructions

1. Create the shared `DATA_QUALITY_LOG` table.
2. Execute the staging table creation statements.
3. Manually import the corresponding CSV files into the staging tables using Oracle SQL Developer.
4. Execute the data profiling and validation queries.
5. Review identified exceptions and applicable cleaning rules.
6. Execute the cleaning and transformation statements.
7. Verify record counts and correction results before committing.
8. Execute the reconciliation queries using the validated clean tables.
9. Review unmatched shipments and invoicing quantity discrepancies.

Execute the scripts in numerical order to satisfy cross-table dependencies.

Data preparation scripts (00–05) are intended for one-time execution. Repeated execution of INSERT statements may generate duplicate log entries or primary key constraint violations.

The reconciliation script (06) contains read-only queries and can be executed repeatedly after data preparation.

[View raw datasets](../data/)

## 5. Data Quality Checks

The following checks are applied where relevant to each dataset.

| Data Quality Dimension | Validation Method |
|------------------------|-------------------|
| Completeness | Identify missing and blank values |
| Uniqueness | Detect duplicate business keys |
| Validity | Validate identifier patterns, dates, and numeric values |
| Consistency | Identify inconsistent capitalization, whitespace, and categorical values |
| Referential Consistency | Investigate missing or invalid references using related tables |
| Traceability | Record cleaning decisions and retained record references |

## 6. Data Cleaning Rules

### Customer and Product

Customer and product master data are validated for:

- Duplicate primary keys
- Missing values
- Identifier format inconsistencies
- Inconsistent categorical values
- Numeric conversion errors

Validated records are transferred to the clean tables with the appropriate data types.

### Shipment

| Rule ID | Data Quality Issue | Cleaning Action |
|---------|-------------------|-----------------|
| SHP-DQ-001 | Exact duplicate shipment records | Retain the record with a valid source row ID and exclude the duplicate |

### Order

| Rule ID | Data Quality Issue | Cleaning Action |
|---------|-------------------|-----------------|
| ORD-DQ-001 | Non-standard date format | Convert MM/DD/YYYY values to YYYY-MM-DD |
| ORD-DQ-002 | Extra whitespace in product IDs | Remove leading and trailing whitespace |
| ORD-DQ-003 | Inconsistent customer name formatting | Standardize capitalization and remove extra whitespace |
| ORD-DQ-004 | Inconsistent order status formatting | Standardize capitalization and remove extra whitespace |
| ORD-DQ-005 | Exact duplicate order records | Retain the valid source record and exclude the duplicate |
| ORD-DQ-007 | Invalid calendar date with related order lines | Infer the order date from other lines of the same order |
| ORD-DQ-008 | Invalid calendar date without related order lines | Estimate the order date using the average interval between order and requested shipment dates for the same customer and product |
| ORD-DQ-009 | Missing customer ID | Retrieve the customer ID from customer master data using the customer name |

### Invoice

| Rule ID | Data Quality Issue | Cleaning Action |
|---------|-------------------|-----------------|
| INV-DQ-001 | Exact duplicate invoice records | Retain the valid source record and exclude the duplicate |
| INV-DQ-002 | Missing invoice line ID | Derive the identifier from the observed source row ID pattern |
| INV-DQ-003 | Invalid shipment line ID | Infer the shipment reference using the order line ID and matching quantity |

## 7. Duplicate Detection Methodology

Duplicate detection uses analytic functions to compare business keys and record contents.

Two metrics are calculated:

- `KEY_COUNT`: Number of records sharing the same business key.
- `CONTENT_COUNT`: Number of records sharing identical business field values, excluding the source row ID.

### Classification Logic

| KEY_COUNT | CONTENT_COUNT | Interpretation |
|-----------|---------------|----------------|
| 1 | 1 | Unique record |
| 2 | 2 | Exact duplicate group |
| 2 | 1 | Conflicting records requiring investigation |
| 3 | 3 | Exact duplicate group |
| 3 | 2 | Partially matching records requiring investigation |

The intended exclusion rule requires identical business field values and an identifiable record to retain.

Excluded records remain available in the staging tables, and the retained source row ID is recorded in the data quality log.

## 8. Data Quality Log

A centralized `DATA_QUALITY_LOG` table is used to maintain record-level traceability across transactional datasets.

| Column | Description |
|--------|-------------|
| LOG_ID | Unique log entry identifier |
| SOURCE_TABLE | Original staging table |
| SOURCE_ROW_ID | Original source record identifier |
| BUSINESS_KEY | Relevant business identifier |
| RULE_ID | Applied data quality rule |
| COLUMN_NAME | Affected column |
| ORIGINAL_VALUE | Value before correction |
| CLEANED_VALUE | Corrected or inferred value |
| ISSUE_TYPE | Data quality issue classification |
| ISSUE_DESCRIPTION | Description of the identified issue |
| CLEANING_ACTION | Applied cleaning action |
| RETAINED_ROW_ID | Reference to the retained record for duplicate exclusions |
| PROCESSED_AT | Processing timestamp |

The log supports investigation of:

- Which records were affected
- What issues were identified
- What values were changed
- Which rules were applied
- Which duplicate records were retained or excluded

## 9. Post-Cleaning Validation

Record counts are reconciled between staging tables, clean tables, and documented exclusions.

```text
Expected Clean Record Count
    = Raw Record Count
    - Distinct Excluded Record Count
```

Field-level corrections should not reduce the number of retained records.

Additional validation includes:

- Primary key uniqueness
- Missing value verification
- Corrected identifier format checks
- Review of excluded records
- Verification of cross-table mappings

## 10. SQL Techniques

| Technique | Application |
|-----------|-------------|
| Common Table Expressions (CTEs) | Organize intermediate query results |
| Analytic Functions | Identify duplicate records and calculate group statistics |
| Self Joins | Retrieve reference values from related records |
| LEFT JOIN / INNER JOIN | Perform cross-table matching |
| NOT EXISTS | Exclude documented duplicate records |
| REGEXP_LIKE | Validate identifier and text patterns |
| REGEXP_REPLACE | Profile inconsistent date formats |
| VALIDATE_CONVERSION | Identify invalid date and numeric values |
| COALESCE | Prioritize corrected values over original values |
| TRIM / INITCAP | Standardize text values |
| TO_DATE / TO_NUMBER | Convert source values to target data types |
| LISTAGG / USER_TAB_COLUMNS | Generate column lists for record comparison |

## 11. Assumptions and Limitations

- All datasets are synthetic.
- Cleaning decisions are based on observed data patterns and available reference data.
- Customer names are assumed to uniquely identify customers when used for missing ID recovery.
- Estimated order dates are treated as inferred values and would require business confirmation in a production environment.
- Shipment references inferred using matching quantities may introduce bias into subsequent quantity reconciliation.
- Original source records are retained to allow corrections and assumptions to be revisited.
- The scripts are designed for batch data preparation and do not implement automated incremental loading.

## Related Resources

- [Project Overview](../README.md)

## 12. Reconciliation Methodology

Reconciliation is performed using the validated ORDER_CLEAN,
SHIPMENT_CLEAN, and INVOICE_CLEAN tables.

The analysis focuses on invoicing completeness and quantity
consistency after shipment.

### Reconciliation Rules

| Rule ID | Business Scenario | Identification Logic | Review Status |
|---------|-------------------|----------------------|---------------|
| REC-001 | Shipment without a corresponding invoice | No matching invoice line exists for a delivered or in-transit shipment | Need to Check Invoice Status |
| REC-002 | Invoicing quantity discrepancy | Total invoiced quantity differs from shipped quantity | Need to Check Invoice QTY |

### Matching Logic

| Source Table | Related Table | Matching Key |
|--------------|---------------|--------------|
| ORDER_CLEAN | SHIPMENT_CLEAN | ORDER_LINE_ID |
| SHIPMENT_CLEAN | INVOICE_CLEAN | SHIPMENT_LINE_ID |

### Handling Split Invoicing

A single shipment line may correspond to multiple invoice lines,
either within the same invoice or across multiple invoices.

To accommodate these scenarios, invoiced quantities are aggregated
at the shipment line level using an analytic function while
preserving individual invoice line details.

    SUM(INVOICED_QTY) OVER (PARTITION BY SHIPMENT_LINE_ID)

This approach supports both single-line and split invoicing
without requiring separate reconciliation rules.

### Quantity Difference Calculation

    Quantity Difference = Total Invoiced Quantity - Shipped Quantity

| Result | Interpretation |
|--------|----------------|
| Greater than 0 | Invoiced quantity exceeds shipped quantity |
| Less than 0 | Invoiced quantity is below shipped quantity |
| Equal to 0 | Invoiced and shipped quantities match |

### Reconciliation Assumptions

- Invoicing is triggered after shipment.
- Partial shipments and partial invoicing are allowed.
- Unshipped quantities are excluded from invoice completeness checks.
- Quantity reconciliation is performed at the shipment line level.
- Invoice line details are retained for transaction-level investigation.
- Identified discrepancies require business confirmation before being classified as billing errors.
- [Source Data](../data/)
- [Power BI Dashboard](../powerbi/)

## 13. Reconciliation Results

The reconciliation identified 239 records requiring
further review by sales and accounting teams.

### Exception Summary

| Rule ID | Exception Category | Record Count |
|---------|--------------------|-------------:|
| REC-001 | Shipments without corresponding invoices | 121 |
| REC-002 | Invoice lines associated with quantity discrepancies | 118 |
| | **Total Records for Review** | **239** |

### Quantity Discrepancy Breakdown

| Metric | Count |
|--------|------:|
| Invoice lines requiring quantity review | 118 |
| Distinct shipment lines affected | 115 |
| Shipment lines with a single invoice line | 112 |
| Shipment lines with multiple invoice lines | 3 |

The difference between invoice line counts and shipment
line counts is attributable to split invoicing.

Quantity differences are calculated at the shipment line
level and may repeat across multiple invoice lines.

### Cross-Validation with Power BI

The SQL reconciliation results were compared against
the independently developed Power BI dashboard.

| Exception Category | Oracle SQL | Power BI | Validation |
|--------------------|-----------:|---------:|------------|
| Missing invoice references | 121 | 121 | Matched |
| Quantity discrepancies | 118 | 118 | Matched |
| **Total** | **239** | **239** | **Matched** |

Both implementations produced consistent exception counts.

### Business Interpretation

Identified exceptions require further investigation by
sales and accounting teams.

Without a defined invoicing policy or billing schedule,
these records cannot be conclusively classified as missed
invoices or billing errors.
