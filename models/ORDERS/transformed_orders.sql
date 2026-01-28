-- models/ORDERS/transforemed_orders.sql
-- Normalize & cast raw columns into analytics-friendly types

{{ config(materialized='table', alias='orders_report') }}

with source as (
    select * from {{ source('bigquery_source', 'sales_data_example') }}
),

clean as (
    select
        -- Keys
        cast(ORDERNUMBER as int64)            as order_number,
        cast(ORDERLINENUMBER as int64)        as order_line_number,

        -- Quantities & prices
        cast(QUANTITYORDERED as int64)        as quantity_ordered,
        cast(PRICEEACH as float64)            as price_each,
        cast(SALES as float64)                as sales_raw,   -- may be null or inconsistent

        -- Reliable line total (prefer computed)
        cast(QUANTITYORDERED as int64) * cast(PRICEEACH as float64) as line_total,

        -- Dates & calendar
        cast(ORDERDATE as timestamp)          as order_ts,
        date(cast(ORDERDATE as timestamp))    as order_date,
        extract(year  from cast(ORDERDATE as timestamp)) as order_year,
        extract(month from cast(ORDERDATE as timestamp)) as order_month,
        extract(quarter from cast(ORDERDATE as timestamp)) as order_quarter,
        cast(YEAR_ID as int64)                as year_id,     -- if present, keep both
        cast(MONTH_ID as int64)               as month_id,
        cast(QTR_ID as int64)                 as qtr_id,

        -- Status cleanup (upper, trimmed)
        upper(trim(STATUS))                   as status,

        -- Product attributes
        upper(trim(PRODUCTLINE))              as product_line,
        upper(trim(PRODUCTCODE))              as product_code,
        cast(MSRP as int64)                   as msrp,

        -- Customer attributes
        trim(CUSTOMERNAME)                    as customer_name,
        trim(CONTACTFIRSTNAME)                as contact_first_name,
        trim(CONTACTLASTNAME)                 as contact_last_name,

        -- BigQuery-safe full name (handles nulls + extra spaces)
        trim(
          concat(
            coalesce(trim(CONTACTFIRSTNAME), ''),
            case when trim(CONTACTFIRSTNAME) is not null
                      and trim(CONTACTFIRSTNAME) != ''
                      and trim(CONTACTLASTNAME) is not null
                      and trim(CONTACTLASTNAME)  != ''
                 then ' ' else '' end,
            coalesce(trim(CONTACTLASTNAME), '')
          )
        )                                     as contact_full_name,

        trim(PHONE)                           as phone,

        trim(ADDRESSLINE1)                    as address_line1,
        nullif(trim(ADDRESSLINE2), '')        as address_line2,
        initcap(trim(CITY))                   as city,
        upper(trim(`STATE`))                    as `state`,        -- keep UK/US style codes uppercased
        upper(trim(POSTALCODE))               as postal_code,
        initcap(trim(COUNTRY))                as country,
        upper(trim(TERRITORY))                as territory,

        -- Deal size bucketing (normalize to canonical buckets)
        case upper(trim(DEALSIZE))
            when 'SMALL'  then 'SMALL'
            when 'MEDIUM' then 'MEDIUM'
            when 'LARGE'  then 'LARGE'
            else 'UNKNOWN'
        end                                           as deal_size

    from source
)

select * from clean