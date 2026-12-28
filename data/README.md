# Data Dictionary

## Overview

This folder contains five synthetic datasets used for
order-to-invoice reconciliation and data quality analysis.

All records are simulated for educational and portfolio
purposes. No real customer or commercial transaction
data is included.

## Dataset Overview

| Dataset | Data Category | Primary Key | Granularity |
|---------|---------------|-------------|-------------|
| Customers | Master Data | customer_id | One row per customer |
| Products | Master Data | product_id | One row per product |
| Orders | Transactional Data | order_line_id | One row per order line |
| Shipments | Transactional Data | shipment_line_id | One row per shipment line |
| Invoices | Transactional Data | invoice_line_id | One row per invoice line |

## Data Type Definitions

The expected data types describe the intended logical
structure of each field.

All fields are initially imported into Oracle staging
tables as VARCHAR2 to preserve original source values
and allow validation before type conversion.

## Data Relationships

- One customer may have multiple orders.
- One product may appear in multiple order lines.
- One order may contain multiple order lines.
- One order line may have multiple shipment lines.
- One shipment line may have multiple invoice lines.
- Partial shipments and partial invoicing are allowed.

## Data Quality Considerations

The raw datasets intentionally contain data quality issues
to simulate real-world data preparation scenarios.

These include:

- Duplicate records
- Missing identifiers
- Invalid dates
- Inconsistent date formats
- Extra whitespace
- Inconsistent capitalization
- Invalid cross-table references

Detailed cleaning rules and handling methodologies are
documented in the [SQL documentation](../sql/README.md).

## Field Definitions

### 1. Customers

| Field Name | Expected Data Type | Description |
|------------|--------------------|-------------|
| customer_id | Text | Unique customer identifier and primary key. |
| customer_name | Text | Canonical customer name maintained in the customer master table. |
| segment | Text | Enterprise, Midmarket or Small Business. |
| industry | Text | Fictional customer industry. |
| city | Text | Fictional customer city. |
| state | Text | US state abbreviation. |
| region | Text | Custom commercial region used in this exercise. |
| payment_terms_days | Integer | Payment terms of 30, 45 or 60 calendar days. |

### 2. Products

| Field Name | Expected Data Type | Description |
|------------|--------------------|-------------|
| product_id | Text | Unique product identifier and primary key. |
| product_name | Text | Simulated product label. |
| category | Text | One of five product categories. |
| uom | Text | Unit of measure (EA). |
| list_price_usd | Decimal | Reference list price in USD. |
| standard_unit_cost_usd | Decimal | Reference standard unit cost in USD. |
| standard_lead_days | Integer | Base lead time in calendar days. |

### 3. Order

| Field Name | Expected Data Type | Description |
|------------|--------------------|-------------|
| source_row_id | Text | Import lineage ID, unique within each file. Not a transaction key. |
| order_id | Text | Order header ID. One order may contain multiple product lines. |
| order_line_id | Text | Unique order line identifier. Primary key of the clean order table. |
| order_date | Date | Raw date text, usually ISO. Some dates need cleaning. |
| requested_ship_date | Date | Promised shipment date; compare with actual ship_date. |
| customer_id | Text | Customer foreign key to Customers. |
| customer_name | Text | Customer name recorded on order. Prefer canonical master name. |
| product_id | Text | Product foreign key to Products. |
| order_qty | Integer | Ordered quantity in EA. |
| unit_price_usd | Decimal | Agreed net unit price in USD. Discounts are already included. |
| unit_cost_usd | Decimal | Historical unit cost snapshot. A missing cost is not zero. |
| order_status | Text | Line status at snapshot: Open, Partially Shipped, Shipped or Canceled. |
| sales_channel | Text | Direct, Distributor, or Online. Consistent within each order. |
| currency | text | All transactions are in USD. |
