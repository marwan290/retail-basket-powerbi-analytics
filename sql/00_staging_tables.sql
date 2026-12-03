/*
    Staging tables for the Instacart Market Basket Analysis files.

    The public extract has no prices and no calendar dates. Those are added
    later by the dw views in 01_dw_star_schema.sql.

    Expected files (do not commit them):

        aisles.csv
        departments.csv
        products.csv
        orders.csv
        order_products__prior.csv
        order_products__train.csv

    Load them with BULK INSERT or the Import Flat File wizard after you set
    the file path. The tables are created only when they are missing, so
    rerunning this script will not wipe a database that is already loaded.
*/

IF OBJECT_ID(N'dbo.aisles', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.aisles (
        aisle_id int NOT NULL,
        aisle varchar(255) NULL,
        CONSTRAINT PK_aisles PRIMARY KEY CLUSTERED (aisle_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.departments', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.departments (
        department_id int NOT NULL,
        department varchar(255) NULL,
        CONSTRAINT PK_departments PRIMARY KEY CLUSTERED (department_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.products', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.products (
        product_id int NOT NULL,
        product_name varchar(500) NULL,
        aisle_id int NULL,
        department_id int NULL,
        CONSTRAINT PK_products PRIMARY KEY CLUSTERED (product_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.orders', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.orders (
        order_id int NOT NULL,
        user_id int NOT NULL,
        eval_set varchar(10) NULL,
        order_number int NULL,
        order_dow tinyint NULL,
        order_hour_of_day tinyint NULL,
        days_since_prior_order float NULL,
        CONSTRAINT PK_orders PRIMARY KEY CLUSTERED (order_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.order_products__prior', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.order_products__prior (
        order_id int NOT NULL,
        product_id int NOT NULL,
        add_to_cart_order int NULL,
        reordered tinyint NULL
    );
END;
GO

IF OBJECT_ID(N'dbo.order_products__train', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.order_products__train (
        order_id int NOT NULL,
        product_id int NOT NULL,
        add_to_cart_order int NULL,
        reordered tinyint NULL
    );
END;
GO
