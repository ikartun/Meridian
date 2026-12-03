-- User Story:
-- Merge customer loyalty accounts across regions.
--
-- Matching criteria:
-- Customers are considered the same when they have the same:
--   1. Email
--   2. First name
--   3. Last name


BEGIN TRANSACTION;


-- Step 1: Find customers with fragmented loyalty accounts
WITH duplicated_customers AS (
    SELECT
        LOWER(email)      AS normalized_email,
        LOWER(first_name) AS normalized_first_name,
        LOWER(last_name)  AS normalized_last_name,
        MIN(customer_account_id) AS primary_account_id
    FROM customer_accounts
    GROUP BY
        LOWER(email),
        LOWER(first_name),
        LOWER(last_name)
    HAVING COUNT(*) > 1
),


-- Step 2: Map every fragmented account to one primary account
account_mapping AS (
    SELECT
        ca.customer_account_id AS old_account_id,
        dc.primary_account_id  AS merged_account_id
    FROM customer_accounts ca
    JOIN duplicated_customers dc
        ON LOWER(ca.email) = dc.normalized_email
       AND LOWER(ca.first_name) = dc.normalized_first_name
       AND LOWER(ca.last_name) = dc.normalized_last_name
)


-- Step 3: Update customer_orders to reference the merged account
UPDATE customer_orders orders
SET customer_account_id = mapping.merged_account_id
FROM account_mapping mapping
WHERE orders.customer_account_id = mapping.old_account_id
  AND mapping.old_account_id <> mapping.merged_account_id;


-- Step 4: Combine loyalty information from all fragmented accounts
UPDATE customer_accounts primary_account
SET
    loyalty_points = merged_data.total_loyalty_points,
    lifetime_spend = merged_data.total_lifetime_spend,
    last_order_date = merged_data.latest_order_date,
    updated_at = CURRENT_TIMESTAMP
FROM (
    SELECT
        mapping.merged_account_id,
        SUM(COALESCE(account.loyalty_points, 0)) AS total_loyalty_points,
        SUM(COALESCE(account.lifetime_spend, 0)) AS total_lifetime_spend,
        MAX(account.last_order_date) AS latest_order_date
    FROM account_mapping mapping
    JOIN customer_accounts account
        ON account.customer_account_id = mapping.old_account_id
    GROUP BY mapping.merged_account_id
) merged_data
WHERE primary_account.customer_account_id =
      merged_data.merged_account_id;


-- Step 5: Delete fragmented customer accounts
DELETE FROM customer_accounts
WHERE customer_account_id IN (
    SELECT old_account_id
    FROM account_mapping
    WHERE old_account_id <> merged_account_id
);


COMMIT;