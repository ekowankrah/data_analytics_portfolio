-- Volta Sales: database schema (MySQL 8.0.16+ is needed for the CHECK constraints)
-- Run this once in MySQL Workbench before running 02_load_mysql.ipynb.

CREATE DATABASE IF NOT EXISTS volta_sales
  CHARACTER SET utf8mb4          -- utf8mb4 because the notes column contains emoji
  COLLATE utf8mb4_unicode_ci;
USE volta_sales;

-- One row per product
CREATE TABLE products (
  product_id   INT AUTO_INCREMENT PRIMARY KEY,
  product_name VARCHAR(60) NOT NULL UNIQUE,
  category     VARCHAR(30) NOT NULL
);

-- One row per customer, identified by phone number
CREATE TABLE customers (
  customer_id   INT AUTO_INCREMENT PRIMARY KEY,
  phone         CHAR(10) NOT NULL UNIQUE,
  customer_name VARCHAR(80),
  email         VARCHAR(100),
  city          VARCHAR(30),
  region        VARCHAR(40)
);

-- One row per order (customer_id is NULL when the order has no phone number)
CREATE TABLE orders (
  order_id    VARCHAR(12) PRIMARY KEY,
  order_date  DATE,
  customer_id INT,
  pay_method  VARCHAR(20),
  sales_rep   VARCHAR(40),
  status      VARCHAR(15),
  FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- One row per order line. delivery_date lives here because the lines of one
-- order can have different delivery dates.
CREATE TABLE order_items (
  item_id        INT AUTO_INCREMENT PRIMARY KEY,
  order_id       VARCHAR(12) NOT NULL,
  product_id     INT,
  qty            INT,
  unit_price_ghs DECIMAL(10,2),   -- DECIMAL (not FLOAT) so money adds up exactly
  discount       DECIMAL(4,2),
  total_ghs      DECIMAL(12,2),
  delivery_date  DATE,
  notes          VARCHAR(255),
  needs_review   TINYINT(1) NOT NULL DEFAULT 0,
  FOREIGN KEY (order_id)   REFERENCES orders(order_id),
  FOREIGN KEY (product_id) REFERENCES products(product_id),
  CHECK (qty > 0),
  CHECK (discount BETWEEN 0 AND 0.5)
);
