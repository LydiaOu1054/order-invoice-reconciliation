# Order-to-Invoice Reconciliation

An order-to-invoice reconciliation project using Oracle SQL and Power BI to investigate data quality issues, identify potential invoicing discrepancies, and support transaction reviews by sales and accounting teams.

## Business Background

In a sales and fulfillment process, discrepancies between orders, shipments, and invoices may result in incomplete billing, inaccurate transaction records, or additional manual reconciliation efforts.

This project uses synthetic business data to simulate these scenarios and develop a structured approach to data validation, cleaning, and exception identification.

## Business Objectives

- Identify shipped orders without corresponding invoices.
- Compare shipped quantities against invoiced quantities.
- Distinguish between delivered and in-transit shipments.
- Identify transactions requiring further business confirmation.
- Maintain traceability throughout the data cleaning process.

## Tools & Technologies

| Tool | Application |
|------|-------------|
| Oracle Database | Data storage and relational table design |
| Oracle SQL | Data profiling, validation, cleaning, and transformation |
| SQL Developer | Database development and CSV import |
| Power Query | Data preparation and transformation |
| Power BI | Interactive dashboards and reporting |
| DAX | Measures and reconciliation calculations |

## Data Sources

The project uses five synthetic datasets containing master and transactional data.

| Dataset | Description |
|---------|-------------|
| Customer | Customer information and payment terms |
| Product | Product information, pricing, and standard costs |
| Order | Sales order details and requested shipment dates |
| Shipment | Shipment quantities, dates, and delivery status |
| Invoice | Invoice quantities, amounts, and payment due dates |

[View source datasets](data/)

## Data Quality and Preparation

### Oracle SQL

Raw CSV files are imported into staging tables using text-based columns to preserve original values, including invalid or inconsistently formatted records.

The data preparation process includes:

- Data profiling and completeness checks
- Primary key validation and duplicate detection
- Date and numeric format validation
- Whitespace removal and text standardization
- Missing value identification and correction
- Cross-table data mapping
- Data type conversion
- Record count reconciliation

A centralized `DATA_QUALITY_LOG` table records identified issues, original values, corrected values, cleaning actions, and retained record references.

Original records are preserved in staging tables to support traceability and subsequent review.

[View Oracle SQL scripts](sql/)

### Examples of Data Quality Issues

| Data Issue | Treatment |
|------------|-----------|
| Exact duplicate records | Retain one validated record and log excluded duplicates |
| Inconsistent date formats | Standardize date formats before conversion |
| Invalid calendar dates | Infer replacement dates using related records or estimated lead times |
| Missing customer IDs | Retrieve IDs from customer master data |
| Missing invoice line IDs | Derive IDs from observed source record patterns |
| Invalid shipment references | Infer matches using order line IDs and quantities |
| Inconsistent text formatting | Remove extra whitespace and standardize capitalization |

## Power BI Dashboard

The interactive dashboard supports three areas of investigation:

1. **Unmatched Shipments and Invoices** 
   Identify shipments without corresponding invoices and investigate quantity discrepancies.

2. **Shipment Status Analysis**  
   Review shipment status to distinguish delivered transactions from shipments still in transit.

3. **Transactions for Review**  
   Provide transaction-level details to support further investigation by sales and accounting personnel.

[View Power BI project](powerbi/)

[View dashboard screenshots](powerbi/screenshots/)

## Assumptions and Limitations

- All datasets are synthetic and intended for analytical practice.
- Invoicing is assumed to occur after shipment.
- Unshipped quantities are excluded from missing-invoice checks.
- Inferred corrections are based on available data and would
  require business confirmation in a production environment.
- Shipment references inferred using matching quantities may
  limit independent validation of quantity discrepancies.
- Without a defined invoicing policy, unmatched transactions
  are classified as requiring review rather than confirmed
  billing errors.

## Project Structure

```text
order-invoice-reconciliation/
├── data/           Raw synthetic datasets
├── sql/            Oracle SQL validation and cleaning scripts
├── powerbi/        Power BI report and documentation
│   └── screenshots/
└── README.md       Project overview
```

## How to Explore

### Power BI

Download the `.pbix` file from the Power BI folder and open it using Power BI Desktop. The report can be explored using the imported data without refreshing the data sources.

### Oracle SQL

The SQL scripts are numbered according to their intended execution sequence. Create the staging tables and manually import the corresponding CSV files before executing the validation and cleaning statements.

The Oracle SQL scripts and Power BI report currently represent separate implementations of data preparation using the same underlying synthetic datasets.

## Power BI Dashboard
![Power BI Dashboard](powerbi/screenshots/Q1_Unmatched_Shipments%20%26%20Invoice.png)
