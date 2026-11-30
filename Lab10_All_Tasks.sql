-- LABORATORY WORK №10
-- SQL TRANSACTIONS AND ISOLATION LEVELS
-- DBMS: PostgreSQL
--
-- This is ONE complete SQL file. Run only the section you need.
-- Sections marked SESSION 1 / SESSION 2 require two separate database sessions.
-- Do not run both sides of a two-session demonstration in one session.
-- In DataGrip, select and execute the required statements/section.
--
-- PostgreSQL notes:
-- 1) READ UNCOMMITTED behaves as READ COMMITTED in PostgreSQL (no dirty reads).
-- 2) PostgreSQL REPEATABLE READ prevents phantom reads using a stable snapshot.
-- 3) SERIALIZABLE may abort a transaction with SQLSTATE 40001; retry it.

-- ============================================================
-- 3.1 SETUP: TABLES AND TEST DATA
-- Run this section once before the tasks.
-- ============================================================

DROP TABLE IF EXISTS sells_demo;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS accounts;

CREATE TABLE accounts (
    id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    balance DECIMAL(10, 2) DEFAULT 0.00
);

CREATE TABLE products (
    id SERIAL PRIMARY KEY,
    shop VARCHAR(100) NOT NULL,
    product VARCHAR(100) NOT NULL,
    price DECIMAL(10, 2) NOT NULL
);

INSERT INTO accounts (name, balance) VALUES
    ('Alice', 1000.00),
    ('Bob', 500.00),
    ('Wally', 750.00);

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

SELECT * FROM accounts ORDER BY id;
SELECT * FROM products ORDER BY id;


-- ============================================================
-- 3.2 TASK 1: BASIC TRANSACTION WITH COMMIT
-- Expected: Alice = 900.00, Bob = 600.00.
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 100.00
WHERE name = 'Alice';

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Bob';

COMMIT;

SELECT name, balance
FROM accounts
WHERE name IN ('Alice', 'Bob')
ORDER BY name;

-- Answers:
-- a) Alice: 900.00; Bob: 600.00.
-- b) Both updates succeed or fail together; money cannot be debited
--    without being credited to the other account.
-- c) Without a transaction, a crash between the statements could leave
--    Alice debited while Bob has not received the money.


-- ============================================================
-- 3.3 TASK 2: ROLLBACK
-- Expected before ROLLBACK: Alice = 400.00.
-- Expected after ROLLBACK: Alice = 900.00.
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 500.00
WHERE name = 'Alice';

SELECT * FROM accounts WHERE name = 'Alice';

ROLLBACK;

SELECT * FROM accounts WHERE name = 'Alice';

-- Answers:
-- a) 400.00.
-- b) 900.00.
-- c) Use ROLLBACK when an operation has an incorrect amount,
--    invalid data, or a later step of a business process fails.


-- ============================================================
-- 3.4 TASK 3: SAVEPOINTS
-- Expected final balances: Alice = 800, Bob = 600, Wally = 850.
-- ============================================================

BEGIN;

UPDATE accounts
SET balance = balance - 100.00
WHERE name = 'Alice';

SAVEPOINT my_savepoint;

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Bob';

ROLLBACK TO SAVEPOINT my_savepoint;

UPDATE accounts
SET balance = balance + 100.00
WHERE name = 'Wally';

COMMIT;

SELECT name, balance
FROM accounts
WHERE name IN ('Alice', 'Bob', 'Wally')
ORDER BY name;

-- Answers:
-- a) Alice = 800.00; Bob = 600.00; Wally = 850.00.
-- b) Bob was credited temporarily, but the update was undone by
--    ROLLBACK TO SAVEPOINT. Bob has no additional credit in the final state.
-- c) SAVEPOINT rolls back only part of a transaction and preserves
--    earlier operations.


-- ============================================================
-- 3.5 TASK 4: ISOLATION LEVEL DEMONSTRATION
-- TWO SESSIONS ARE REQUIRED.
-- First restore the initial products data by running this reset once.
-- ============================================================

DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

-- TASK 4 / SCENARIO A: READ COMMITTED
-- SESSION 1: execute first, then leave the transaction open.
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;

SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

-- SESSION 2: execute while SESSION 1 is still open.
-- (Run this block in a second query console / connection.)
BEGIN;

DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Fanta', 3.50);

COMMIT;

-- SESSION 1: after Session 2 commits, run this SELECT, then COMMIT.
SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

COMMIT;

-- Expected: Session 1 first sees Coke and Pepsi, then sees Fanta.
-- READ COMMITTED takes a fresh snapshot for each statement.
--
-- TASK 4 / SCENARIO B: SERIALIZABLE
-- Reset the data before repeating the scenario.
DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

-- SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;

SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

-- SESSION 2 (second connection):
BEGIN;

DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Fanta', 3.50);

COMMIT;

-- SESSION 1:
SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

COMMIT;

-- Expected in PostgreSQL: Session 1 reads its original snapshot
-- (Coke and Pepsi), not Fanta. Serializable transactions may be aborted
-- in more complex read/write dependency patterns; retry if SQLSTATE 40001.
--
-- Answers:
-- a) READ COMMITTED: Coke and Pepsi first; Fanta after Session 2 commits.
-- b) SERIALIZABLE: Session 1 continues to read its transaction snapshot.
-- c) READ COMMITTED refreshes the snapshot per statement. SERIALIZABLE
--    guarantees an outcome equivalent to some serial execution.


-- ============================================================
-- 3.6 TASK 5: PHANTOM READ DEMONSTRATION
-- TWO SESSIONS ARE REQUIRED.
-- Reset data first.
-- ============================================================

DELETE FROM products WHERE shop = 'Joe''s Shop';

INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

-- SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;

SELECT MAX(price), MIN(price)
FROM products
WHERE shop = 'Joe''s Shop';

-- SESSION 2 (second connection):
BEGIN;

INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Sprite', 4.00);

COMMIT;

-- SESSION 1: run again before committing.
SELECT MAX(price), MIN(price)
FROM products
WHERE shop = 'Joe''s Shop';

COMMIT;

-- Expected in PostgreSQL: both reads return MAX = 3.00 and MIN = 2.50.
-- Session 1 does not see Sprite because REPEATABLE READ uses one snapshot.
--
-- Answers:
-- a) No, Session 1 does not see Sprite during the same transaction.
-- b) A phantom read occurs when repeating a condition-based query returns
--    a changed set of rows due to another transaction's insert/delete.
-- c) SERIALIZABLE prevents phantom reads under the SQL standard.
--    PostgreSQL REPEATABLE READ also prevents them.


-- ============================================================
-- 3.7 TASK 6: DIRTY READ DEMONSTRATION
-- TWO SESSIONS ARE REQUIRED.
-- PostgreSQL maps READ UNCOMMITTED to READ COMMITTED, so a dirty read
-- cannot actually occur.
-- ============================================================

INSERT INTO products (shop, product, price)
SELECT 'Joe''s Shop', 'Fanta', 3.50
WHERE NOT EXISTS (
    SELECT 1 FROM products
    WHERE shop = 'Joe''s Shop' AND product = 'Fanta'
);

-- SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

-- SESSION 2 (second connection): execute UPDATE but do not COMMIT.
BEGIN;

UPDATE products
SET price = 99.99
WHERE shop = 'Joe''s Shop' AND product = 'Fanta';

-- SESSION 1: run this while Session 2 has not committed.
SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

-- SESSION 2: undo the uncommitted change.
ROLLBACK;

-- SESSION 1: run again, then commit.
SELECT * FROM products
WHERE shop = 'Joe''s Shop'
ORDER BY id;

COMMIT;

-- Expected: Session 1 never sees 99.99.
-- Answers:
-- a) No. PostgreSQL does not expose another transaction's uncommitted data.
-- b) A dirty read is reading data written by another transaction before
--    that transaction commits.
-- c) Dirty reads can expose temporary data that is later rolled back.
--    PostgreSQL does not permit them, even at READ UNCOMMITTED.


-- ============================================================
-- 4. INDEPENDENT EXERCISE 1
-- Transfer $200 from Bob to Wally only if Bob has sufficient funds.
-- The DO block raises an error if the transfer cannot be completed.
-- ============================================================

BEGIN;

DO $$
DECLARE
    current_balance DECIMAL(10, 2);
BEGIN
    SELECT balance
    INTO current_balance
    FROM accounts
    WHERE name = 'Bob'
    FOR UPDATE;

    IF current_balance IS NULL THEN
        RAISE EXCEPTION 'Account Bob does not exist';
    END IF;

    IF current_balance < 200.00 THEN
        RAISE EXCEPTION 'Insufficient funds: Bob has %', current_balance;
    END IF;

    UPDATE accounts
    SET balance = balance - 200.00
    WHERE name = 'Bob';

    UPDATE accounts
    SET balance = balance + 200.00
    WHERE name = 'Wally';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Account Wally does not exist';
    END IF;
END $$;

COMMIT;

SELECT name, balance
FROM accounts
WHERE name IN ('Bob', 'Wally')
ORDER BY name;

-- If the DO block raises an exception, the transaction is in failed state.
-- Execute ROLLBACK in that session.


-- ============================================================
-- 4. INDEPENDENT EXERCISE 2
-- Multiple savepoints: insert, update, delete, rollback to first savepoint.
-- Final state: Juice exists with price 2.80.
-- ============================================================

BEGIN;

INSERT INTO products (shop, product, price)
VALUES ('Joe''s Shop', 'Juice', 2.80);

SAVEPOINT first_savepoint;

UPDATE products
SET price = 3.20
WHERE shop = 'Joe''s Shop' AND product = 'Juice';

SAVEPOINT second_savepoint;

DELETE FROM products
WHERE shop = 'Joe''s Shop' AND product = 'Juice';

ROLLBACK TO SAVEPOINT first_savepoint;

COMMIT;

SELECT * FROM products
WHERE shop = 'Joe''s Shop' AND product = 'Juice';


-- ============================================================
-- 4. INDEPENDENT EXERCISE 3
-- Two users try to withdraw $200 from Alice's $300 account.
-- TWO SESSIONS ARE REQUIRED. Reset Alice's balance once first.
-- ============================================================

UPDATE accounts SET balance = 300.00 WHERE name = 'Alice';

-- SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;

UPDATE accounts
SET balance = balance - 200.00
WHERE name = 'Alice' AND balance >= 200.00;

-- Keep Session 1 open. Now execute Session 2 in a second connection.

-- SESSION 2:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;

UPDATE accounts
SET balance = balance - 200.00
WHERE name = 'Alice' AND balance >= 200.00;

-- Session 2 waits for Session 1 to finish.
-- After Session 1 commits, PostgreSQL rechecks the WHERE condition.
-- No row is updated in Session 2 because only 100.00 remains.

-- SESSION 1: execute COMMIT.
COMMIT;

-- SESSION 2: after its UPDATE finishes, execute COMMIT.
COMMIT;

SELECT name, balance FROM accounts WHERE name = 'Alice';

-- Expected final balance: 100.00. Only one withdrawal succeeds.
-- Under SERIALIZABLE, one transaction may instead fail with SQLSTATE 40001;
-- the application must retry the entire transaction.


-- ============================================================
-- 4. INDEPENDENT EXERCISE 4
-- Demonstrate Sally observing MAX < MIN when reads are not in one
-- transaction and Joe updates both rows between Sally's two queries.
-- TWO SESSIONS ARE REQUIRED.
-- ============================================================

DROP TABLE IF EXISTS sells_demo;

CREATE TABLE sells_demo (
    shop VARCHAR(100) PRIMARY KEY,
    price DECIMAL(10, 2) NOT NULL
);

INSERT INTO sells_demo (shop, price) VALUES
    ('Shop_A', 10.00),
    ('Shop_B', 20.00);

-- SALLY / SESSION 1, WITHOUT A TRANSACTION:
SELECT MAX(price) AS sally_max FROM sells_demo;
-- Sally gets 20.00. Now Joe executes both UPDATE statements and COMMITs.

-- JOE / SESSION 2:
BEGIN;

UPDATE sells_demo SET price = 30.00 WHERE shop = 'Shop_A';
UPDATE sells_demo SET price = 40.00 WHERE shop = 'Shop_B';

COMMIT;

-- SALLY / SESSION 1:
SELECT MIN(price) AS sally_min FROM sells_demo;
-- Sally gets 30.00. Her two separate reads show MAX = 20 and MIN = 30,
-- so she observes MAX < MIN even though no single database state has this.
--
-- FIX: Sally performs both reads in one REPEATABLE READ transaction.
-- Reset values first, then coordinate Joe's updates between Sally's reads.

UPDATE sells_demo SET price = 10.00 WHERE shop = 'Shop_A';
UPDATE sells_demo SET price = 20.00 WHERE shop = 'Shop_B';

-- SALLY / SESSION 1:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;

SELECT MAX(price) AS sally_max FROM sells_demo;
-- Joe updates and commits in Session 2.
SELECT MIN(price) AS sally_min FROM sells_demo;

COMMIT;

-- JOE / SESSION 2:
BEGIN;

UPDATE sells_demo SET price = 30.00 WHERE shop = 'Shop_A';
UPDATE sells_demo SET price = 40.00 WHERE shop = 'Shop_B';

COMMIT;

-- With REPEATABLE READ, Sally sees one consistent snapshot:
-- MAX = 20.00 and MIN = 10.00, rather than a mixed result.
--
-- Note: For the fixed demonstration, run Sally's first SELECT, then Joe's
-- transaction, then Sally's second SELECT, all in the specified order.


-- ============================================================
-- 5. SELF-ASSESSMENT: ANSWERS
-- ============================================================

-- 1. Atomicity: all operations happen or none. Consistency: constraints
--    remain valid. Isolation: concurrent transactions behave safely.
--    Durability: committed changes survive a crash.
--
-- 2. COMMIT makes changes permanent; ROLLBACK undoes uncommitted changes.
--
-- 3. SAVEPOINT is used to undo part of a transaction while preserving
--    earlier successful operations.
--
-- 4. READ UNCOMMITTED allows dirty reads in systems that implement it.
--    READ COMMITTED sees only committed data but can see changes between
--    statements. REPEATABLE READ keeps a stable view for repeated reads.
--    SERIALIZABLE provides the strongest isolation.
--
-- 5. A dirty read is reading another transaction's uncommitted data.
--    The SQL standard associates it with READ UNCOMMITTED.
--
-- 6. A non-repeatable read occurs when the same row returns a different
--    value on a second read because another transaction updated it.
--
-- 7. A phantom read occurs when repeating a predicate query returns a
--    different set of rows. SERIALIZABLE prevents it; PostgreSQL
--    REPEATABLE READ also prevents it.
--
-- 8. READ COMMITTED often provides better concurrency and fewer
--    serialization failures than SERIALIZABLE.
--
-- 9. Transactions group related operations, while isolation controls
--    how concurrent transactions see each other's changes.
--
-- 10. Uncommitted changes are rolled back during crash recovery;
--     committed changes are durable.
--
-- END OF LABORATORY WORK №10
