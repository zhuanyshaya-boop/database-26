-- Laboratory Work 10: SQL Transactions and Isolation Levels
-- PostgreSQL. Выполнять блоки по порядку в отдельной учебной базе.
CREATE TABLE accounts (id SERIAL PRIMARY KEY, name VARCHAR(100) NOT NULL, balance DECIMAL(10,2) DEFAULT 0.00);
CREATE TABLE products (id SERIAL PRIMARY KEY, shop VARCHAR(100) NOT NULL, product VARCHAR(100) NOT NULL, price DECIMAL(10,2) NOT NULL);
INSERT INTO accounts(name,balance) VALUES ('Alice',1000),('Bob',500),('Wally',750);
INSERT INTO products(shop,product,price) VALUES ('Joe''s Shop','Coke',2.50),('Joe''s Shop','Pepsi',3.00);

-- Task 1
BEGIN;
UPDATE accounts SET balance=balance-100 WHERE name='Alice';
UPDATE accounts SET balance=balance+100 WHERE name='Bob';
COMMIT;
SELECT * FROM accounts ORDER BY id;
-- a) Alice = 900, Bob = 600.
-- b) Перевод должен быть атомарным: обе операции выполняются или обе отменяются.
-- c) Без транзакции деньги могли бы списаться, но не поступить получателю.

-- Task 2
BEGIN;
UPDATE accounts SET balance=balance-500 WHERE name='Alice';
SELECT * FROM accounts WHERE name='Alice';
ROLLBACK;
SELECT * FROM accounts WHERE name='Alice';
-- a) 400. b) 900.
-- c) При ошибке, неверной сумме или нарушении бизнес-правил.

-- Task 3
BEGIN;
UPDATE accounts SET balance=balance-100 WHERE name='Alice';
SAVEPOINT my_savepoint;
UPDATE accounts SET balance=balance+100 WHERE name='Bob';
ROLLBACK TO my_savepoint;
UPDATE accounts SET balance=balance+100 WHERE name='Wally';
COMMIT;
SELECT * FROM accounts ORDER BY id;
-- a) Alice = 800, Bob = 600, Wally = 850.
-- b) Bob временно получил 100, но изменение было отменено.
-- c) SAVEPOINT сохраняет предыдущие изменения внутри той же транзакции.

-- Tasks 4–6: команды второго подключения и порядок действий указаны
-- в комментариях. Выполнять выделенные команды по очереди в двух сессиях,
-- а не запускать весь файл сразу.

-- Task 4A: READ COMMITTED. Сессия 1, шаг 1:
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT * FROM products WHERE shop='Joe''s Shop';
-- Сессия 2, шаг 2 (выполнить без префикса --):
-- BEGIN;
-- DELETE FROM products WHERE shop='Joe''s Shop';
-- INSERT INTO products(shop,product,price) VALUES ('Joe''s Shop','Fanta',3.50);
-- COMMIT;
-- Сессия 1, шаг 3:
SELECT * FROM products WHERE shop='Joe''s Shop';
COMMIT;
-- a) Сначала Coke и Pepsi, затем Fanta.

-- Task 4B: восстановление исходных данных перед повтором.
DELETE FROM products WHERE shop='Joe''s Shop';
INSERT INTO products(shop,product,price) VALUES ('Joe''s Shop','Coke',2.50),('Joe''s Shop','Pepsi',3.00);
-- Сессия 1, шаг 1:
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT * FROM products WHERE shop='Joe''s Shop';
-- Сессия 2, шаг 2: повторить блок сессии 2 из Task 4A.
-- Сессия 1, шаг 3:
SELECT * FROM products WHERE shop='Joe''s Shop';
COMMIT;
-- b) Оба чтения показывают Coke и Pepsi.
-- c) READ COMMITTED использует новый снимок для каждого запроса;
-- SERIALIZABLE сохраняет снимок и контролирует сериализуемость.

-- Task 5: REPEATABLE READ. Сессия 1, шаг 1:
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price),MIN(price) FROM products WHERE shop='Joe''s Shop';
-- Сессия 2, шаг 2:
-- BEGIN;
-- INSERT INTO products(shop,product,price) VALUES ('Joe''s Shop','Sprite',4.00);
-- COMMIT;
-- Сессия 1, шаг 3:
SELECT MAX(price),MIN(price) FROM products WHERE shop='Joe''s Shop';
COMMIT;
-- a) Нет. Оба результата: MAX=3.50, MIN=3.50.
-- b) Фантомное чтение — изменение набора строк при повторном запросе.
-- c) По стандарту SQL SERIALIZABLE; в PostgreSQL также REPEATABLE READ.

-- Task 6: READ UNCOMMITTED. Сессия 1, шаг 1:
BEGIN ISOLATION LEVEL READ UNCOMMITTED;
SELECT * FROM products WHERE shop='Joe''s Shop';
-- Сессия 2, шаг 2:
-- BEGIN;
-- UPDATE products SET price=99.99 WHERE product='Fanta';
-- Сессия 1, шаг 3:
SELECT * FROM products WHERE shop='Joe''s Shop';
-- Сессия 2, шаг 4:
-- ROLLBACK;
-- Сессия 1, шаг 5:
SELECT * FROM products WHERE shop='Joe''s Shop';
COMMIT;
-- a) Нет. PostgreSQL реализует READ UNCOMMITTED как READ COMMITTED.
-- Цена 99.99 была бы ненадёжной, поскольку изменение отменяется.
-- b) Dirty read — чтение незакоммиченных изменений другой транзакции.
-- c) В СУБД, допускающих dirty read, возможны решения на основе неверных данных.

-- Independent Exercise 1
BEGIN;
DO $$
BEGIN
    UPDATE accounts SET balance=balance-200 WHERE name='Bob' AND balance>=200;
    IF NOT FOUND THEN RAISE EXCEPTION 'Недостаточно средств у Bob'; END IF;
    UPDATE accounts SET balance=balance+200 WHERE name='Wally';
    IF NOT FOUND THEN RAISE EXCEPTION 'Получатель не найден'; END IF;
END $$;
COMMIT;
SELECT * FROM accounts ORDER BY id;
-- Alice=800, Bob=400, Wally=1050. При ошибке транзакция не сохраняется.

-- Independent Exercise 2
BEGIN;
INSERT INTO products(shop,product,price) VALUES ('Joe''s Shop','Water',1.50);
SAVEPOINT sp1;
UPDATE products SET price=2.00 WHERE product='Water' AND shop='Joe''s Shop';
SAVEPOINT sp2;
DELETE FROM products WHERE product='Water' AND shop='Joe''s Shop';
ROLLBACK TO sp1;
COMMIT;
SELECT * FROM products ORDER BY id;
-- Итог: Fanta 3.50, Sprite 4.00, Water 1.50.

-- Independent Exercise 3: две сессии снимают по 400 со счёта с балансом 500.
INSERT INTO accounts(name,balance) VALUES ('TestAccount',500);
-- Сессия 1:
BEGIN ISOLATION LEVEL READ COMMITTED;
UPDATE accounts SET balance=balance-400 WHERE name='TestAccount' AND balance>=400;
-- Сессия 2 (запустить до COMMIT сессии 1; UPDATE будет ожидать):
-- BEGIN ISOLATION LEVEL READ COMMITTED;
-- UPDATE accounts SET balance=balance-400 WHERE name='TestAccount' AND balance>=400;
-- Сессия 1:
COMMIT;
-- Сессия 2 после завершения UPDATE:
-- COMMIT;
SELECT * FROM accounts WHERE name='TestAccount';
-- READ COMMITTED: второй UPDATE повторно проверяет условие и обновляет 0 строк.
-- Итог: 100. Для повторного эксперимента сначала восстановить баланс:
UPDATE accounts SET balance=500 WHERE name='TestAccount';
-- Сессия 1:
BEGIN ISOLATION LEVEL REPEATABLE READ;
UPDATE accounts SET balance=balance-400 WHERE name='TestAccount' AND balance>=400;
-- Сессия 2:
-- BEGIN ISOLATION LEVEL REPEATABLE READ;
-- UPDATE accounts SET balance=balance-400 WHERE name='TestAccount' AND balance>=400;
-- Сессия 1:
COMMIT;
-- Сессия 2 получает ошибку сериализации (SQLSTATE 40001):
-- ROLLBACK;
SELECT * FROM accounts WHERE name='TestAccount';
-- Для SERIALIZABLE повторить опыт после восстановления баланса 500,
-- заменив REPEATABLE READ на SERIALIZABLE в обеих сессиях.
-- При конфликте потребуется откат и повтор всей транзакции.
-- READ UNCOMMITTED в PostgreSQL ведёт себя как READ COMMITTED.

-- Independent Exercise 4: MAX < MIN из-за разных снимков данных.
CREATE TABLE sells(shop VARCHAR(100), product VARCHAR(100), price DECIMAL(10,2));
INSERT INTO sells VALUES ('Joe''s Shop','Coke',2.50),('Joe''s Shop','Pepsi',3.00);
-- Sally, сессия 1 (автокоммит):
SELECT MAX(price) FROM sells WHERE shop='Joe''s Shop';
-- Joe, сессия 2:
-- DELETE FROM sells WHERE shop='Joe''s Shop';
-- INSERT INTO sells VALUES ('Joe''s Shop','Fanta',3.50);
-- Sally, сессия 1:
SELECT MIN(price) FROM sells WHERE shop='Joe''s Shop';
-- MAX=3.00 < MIN=3.50, потому что запросы видят разные состояния.
-- Восстановление данных:
DELETE FROM sells;
INSERT INTO sells VALUES ('Joe''s Shop','Coke',2.50),('Joe''s Shop','Pepsi',3.00);
-- Sally, сессия 1:
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price) FROM sells WHERE shop='Joe''s Shop';
-- Joe, сессия 2:
-- BEGIN;
-- DELETE FROM sells WHERE shop='Joe''s Shop';
-- INSERT INTO sells VALUES ('Joe''s Shop','Fanta',3.50);
-- COMMIT;
-- Sally, сессия 1:
SELECT MIN(price) FROM sells WHERE shop='Joe''s Shop';
COMMIT;
-- MAX=3.00, MIN=2.50. Оба запроса видят один снимок.
-- Альтернатива: один SELECT MAX(price), MIN(price) FROM sells.

-- Self-Assessment
-- 1. Atomicity: перевод либо полностью выполнен, либо отменён.
-- Consistency: ограничения базы сохраняются, например CHECK(balance>=0).
-- Isolation: параллельные операции не видят незакоммиченные изменения.
-- Durability: подтверждённый перевод сохраняется после сбоя.
-- 2. COMMIT сохраняет изменения, ROLLBACK отменяет неподтверждённые изменения.
-- 3. SAVEPOINT нужен для отмены части операций без отмены всей транзакции.
-- 4. READ UNCOMMITTED по стандарту допускает грязные, неповторяемые и фантомные чтения.
-- READ COMMITTED исключает грязное чтение, но допускает два других явления.
-- REPEATABLE READ исключает грязное и неповторяемое чтение; по стандарту возможны фантомы.
-- SERIALIZABLE исключает все три явления и аномалии сериализации.
-- В PostgreSQL READ UNCOMMITTED равен READ COMMITTED, а REPEATABLE READ исключает фантомы.
-- 5. Dirty read — чтение незакоммиченных данных. По стандарту допускается READ UNCOMMITTED.
-- В PostgreSQL грязное чтение невозможно на любом уровне изоляции.
-- 6. Non-repeatable read — повторное чтение строки возвращает изменённое значение.
-- Например, другой пользователь изменил баланс и выполнил COMMIT между двумя SELECT.
-- 7. Phantom read — появление или исчезновение строк при повторном запросе с тем же условием.
-- По стандарту предотвращается SERIALIZABLE; в PostgreSQL также REPEATABLE READ.
-- 8. READ COMMITTED часто уменьшает число ошибок сериализации и повторных транзакций.
-- 9. Транзакции обеспечивают атомарность, изоляцию и согласованность при корректной логике,
-- используя снимки данных, блокировки, ограничения и контроль конфликтов.
-- 10. Незакоммиченные изменения после сбоя не становятся видимыми как подтверждённые.

-- Conclusion
-- В ходе работы изучены ACID, COMMIT, ROLLBACK, SAVEPOINT и уровни изоляции.
-- Транзакции позволяют безопасно выполнять связанные операции и управлять конкурентным доступом.
-- Для отчёта необходимо самостоятельно сделать скриншоты реального выполнения всех блоков.
