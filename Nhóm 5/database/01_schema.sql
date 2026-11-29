/* 01_schema.sql: tao lai database Superstore_Nhom5 tu dau.
   CANH BAO: chay file nay se XOA database cu va moi du lieu trong do. */
USE master;
GO
IF DB_ID(N'Superstore_Nhom5') IS NOT NULL
BEGIN
    ALTER DATABASE Superstore_Nhom5 SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE Superstore_Nhom5;
END
GO
CREATE DATABASE Superstore_Nhom5;
GO
USE Superstore_Nhom5;
GO


/* ---------- Nhom danh muc (lookup) ---------- */
CREATE TABLE Regions (
    RegionID    INT IDENTITY(1,1) CONSTRAINT PK_Regions PRIMARY KEY,
    RegionName  NVARCHAR(20) NOT NULL CONSTRAINT UQ_Regions_Name UNIQUE
);

CREATE TABLE States (
    StateID     INT IDENTITY(1,1) CONSTRAINT PK_States PRIMARY KEY,
    StateName   NVARCHAR(50) NOT NULL CONSTRAINT UQ_States_Name UNIQUE,
    RegionID    INT NOT NULL CONSTRAINT FK_States_Regions REFERENCES Regions(RegionID)
);

CREATE TABLE Segments (
    SegmentID   INT IDENTITY(1,1) CONSTRAINT PK_Segments PRIMARY KEY,
    SegmentName NVARCHAR(30) NOT NULL CONSTRAINT UQ_Segments_Name UNIQUE
);

CREATE TABLE ShipModes (
    ShipModeID   INT IDENTITY(1,1) CONSTRAINT PK_ShipModes PRIMARY KEY,
    ShipModeName NVARCHAR(30) NOT NULL CONSTRAINT UQ_ShipModes_Name UNIQUE
);

CREATE TABLE Categories (
    CategoryID   INT IDENTITY(1,1) CONSTRAINT PK_Categories PRIMARY KEY,
    CategoryName NVARCHAR(50) NOT NULL CONSTRAINT UQ_Categories_Name UNIQUE
);

CREATE TABLE SubCategories (
    SubCategoryID   INT IDENTITY(1,1) CONSTRAINT PK_SubCategories PRIMARY KEY,
    CategoryID      INT NOT NULL CONSTRAINT FK_SubCat_Categories REFERENCES Categories(CategoryID),
    SubCategoryName NVARCHAR(50) NOT NULL CONSTRAINT UQ_SubCat_Name UNIQUE
);

CREATE TABLE Suppliers (
    SupplierID   INT IDENTITY(1,1) CONSTRAINT PK_Suppliers PRIMARY KEY,
    SupplierName NVARCHAR(100) NOT NULL CONSTRAINT UQ_Suppliers_Name UNIQUE,
    Email        NVARCHAR(100) NOT NULL
                 CONSTRAINT CK_Suppliers_Email CHECK (Email LIKE '_%@_%._%'),
    Phone        VARCHAR(20)   NULL
);

/* ---------- Nhom nghiep vu ---------- */
CREATE TABLE Products (
    ProductID     VARCHAR(20)   NOT NULL CONSTRAINT PK_Products PRIMARY KEY,
    ProductName   NVARCHAR(200) NOT NULL,
    SubCategoryID INT NOT NULL CONSTRAINT FK_Products_SubCat REFERENCES SubCategories(SubCategoryID),
    SupplierID    INT NOT NULL CONSTRAINT FK_Products_Suppliers REFERENCES Suppliers(SupplierID),
    UnitPrice     DECIMAL(10,2) NOT NULL CONSTRAINT CK_Products_Price CHECK (UnitPrice > 0),
    UnitsInStock  INT NOT NULL CONSTRAINT DF_Products_Stock DEFAULT 0
                  CONSTRAINT CK_Products_Stock CHECK (UnitsInStock >= 0)
);

CREATE TABLE Customers (
    CustomerID   VARCHAR(10)   NOT NULL CONSTRAINT PK_Customers PRIMARY KEY,
    CustomerName NVARCHAR(100) NOT NULL,
    SegmentID    INT NOT NULL CONSTRAINT FK_Customers_Segments REFERENCES Segments(SegmentID),
    Email        NVARCHAR(100) NOT NULL CONSTRAINT UQ_Customers_Email UNIQUE
                 CONSTRAINT CK_Customers_Email CHECK (Email LIKE '_%@_%._%'),
    Phone        VARCHAR(20) NULL
                 CONSTRAINT CK_Customers_Phone CHECK (Phone IS NULL OR Phone NOT LIKE '%[^0-9 +()-]%')
);

CREATE TABLE Orders (
    OrderID     VARCHAR(20)  NOT NULL CONSTRAINT PK_Orders PRIMARY KEY,
    CustomerID  VARCHAR(10)  NOT NULL CONSTRAINT FK_Orders_Customers REFERENCES Customers(CustomerID),
    OrderDate   DATE NOT NULL CONSTRAINT DF_Orders_Date DEFAULT (CAST(GETDATE() AS DATE)),
    ShipDate    DATE NULL,
    ShipModeID  INT  NOT NULL CONSTRAINT FK_Orders_ShipModes REFERENCES ShipModes(ShipModeID),
    ShipCity    NVARCHAR(50) NOT NULL,
    StateID     INT  NOT NULL CONSTRAINT FK_Orders_States REFERENCES States(StateID),
    PostalCode  CHAR(5) NOT NULL
                CONSTRAINT CK_Orders_Postal CHECK (PostalCode LIKE '[0-9][0-9][0-9][0-9][0-9]'),
    Status      VARCHAR(15) NOT NULL CONSTRAINT DF_Orders_Status DEFAULT 'Pending'
                CONSTRAINT CK_Orders_Status CHECK (Status IN ('Pending','Shipped','Delivered','Cancelled')),
    CONSTRAINT CK_Orders_Dates CHECK (ShipDate IS NULL OR ShipDate >= OrderDate)
);

/* Bang trung gian: quan he N-N giua Orders va Products */
CREATE TABLE OrderDetails (
    LineID    INT IDENTITY(1,1) CONSTRAINT PK_OrderDetails PRIMARY KEY,
    OrderID   VARCHAR(20) NOT NULL CONSTRAINT FK_OD_Orders REFERENCES Orders(OrderID) ON DELETE CASCADE,
    ProductID VARCHAR(20) NOT NULL CONSTRAINT FK_OD_Products REFERENCES Products(ProductID),
    Quantity  INT NOT NULL CONSTRAINT CK_OD_Qty CHECK (Quantity > 0),
    UnitPrice DECIMAL(10,2) NOT NULL CONSTRAINT CK_OD_Price CHECK (UnitPrice > 0),   -- gia tai thoi diem ban
    Discount  DECIMAL(3,2) NOT NULL CONSTRAINT DF_OD_Discount DEFAULT 0
              CONSTRAINT CK_OD_Discount CHECK (Discount >= 0 AND Discount <= 1),
    Profit    DECIMAL(12,4) NOT NULL CONSTRAINT DF_OD_Profit DEFAULT 0,
    Sales     AS CAST(Quantity * UnitPrice * (1 - Discount) AS DECIMAL(12,2)) PERSISTED,  -- cot tinh toan
    CONSTRAINT UQ_OD_Order_Product UNIQUE (OrderID, ProductID)
);

/* ---------- Dang nhap / phan quyen (diem cong) ---------- */
CREATE TABLE Users (
    UserID       INT IDENTITY(1,1) CONSTRAINT PK_Users PRIMARY KEY,
    Username     NVARCHAR(50)  NOT NULL CONSTRAINT UQ_Users_Username UNIQUE,
    PasswordHash VARCHAR(255)  NOT NULL,          -- luu hash, khong luu mat khau goc
    FullName     NVARCHAR(100) NOT NULL,
    Role         VARCHAR(10)   NOT NULL CONSTRAINT DF_Users_Role DEFAULT 'User'
                 CONSTRAINT CK_Users_Role CHECK (Role IN ('Admin','User'))
);

/* Index ho tro tim kiem / loc / bao cao */
CREATE INDEX IX_Orders_Customer  ON Orders(CustomerID);
CREATE INDEX IX_Orders_OrderDate ON Orders(OrderDate);
CREATE INDEX IX_OD_Product       ON OrderDetails(ProductID);
CREATE INDEX IX_Products_SubCat  ON Products(SubCategoryID);
GO
