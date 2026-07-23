-- User Story:
-- Remove duplicate customer loyalty accounts across regions.
--
-- Duplicate matching criteria:
--   1. Email
--   2. First name
--   3. Last name
--
-- For each customer, retain the most recently created account
-- and delete all older accounts and their related data.


BEGIN TRANSACTION;


-- Step 1: Rank customer accounts within each duplicate group.
-- The newest account receives rank 1 and will be retained.

CREATE TEMPORARY TABLE duplicate_accounts AS
SELECT
    customer_account_id,
    ROW_NUMBER() OVER (
        PARTITION BY
            LOWER(TRIM(email)),
            LOWER(TRIM(first_name)),
            LOWER(TRIM(last_name))
        ORDER BY
            created_at DESC,
            customer_account_id DESC
    ) AS account_rank
FROM customer_accounts;


-- Step 2: Store the IDs of the older duplicate accounts
-- that must be deleted.

CREATE TEMPORARY TABLE accounts_to_delete AS
SELECT
    customer_account_id
FROM duplicate_accounts
WHERE account_rank > 1;


-- Step 3: Store orders associated with the accounts
-- that will be deleted.

CREATE TEMPORARY TABLE orders_to_delete AS
SELECT
    customer_order_id
FROM customer_orders
WHERE customer_account_id IN (
    SELECT customer_account_id
    FROM accounts_to_delete
);


-- Step 4: Delete transactions associated with those orders.
-- Transactions must be deleted first because they reference orders.

DELETE FROM customer_transactions
WHERE customer_order_id IN (
    SELECT customer_order_id
    FROM orders_to_delete
);


-- Step 5: Delete orders associated with the older accounts.

DELETE FROM customer_orders
WHERE customer_order_id IN (
    SELECT customer_order_id
    FROM orders_to_delete
);


-- Step 6: Delete the older duplicate customer accounts.

DELETE FROM customer_accounts
WHERE customer_account_id IN (
    SELECT customer_account_id
    FROM accounts_to_delete
);


COMMIT;