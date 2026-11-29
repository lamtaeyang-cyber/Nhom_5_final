USE Superstore_Nhom5;
GO

/* ============================================================
   1. VIEWS (Phục vụ Dashboard & Báo cáo thống kê trên Web)
   ============================================================ */

-- View 1: Thống kê Doanh thu & Lợi nhuận theo Năm - Tháng
CREATE OR ALTER VIEW vw_DoanhThuTheoThang AS
SELECT
    YEAR(o.OrderDate) AS Nam,
    MONTH(o.OrderDate) AS Thang,
    COUNT(DISTINCT o.OrderID) AS SoDonHang,
    SUM(od.Quantity) AS TongSanPhamBan,
    CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu,
    CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
FROM Orders o
INNER JOIN OrderDetails od ON o.OrderID = od.OrderID
GROUP BY YEAR(o.OrderDate), MONTH(o.OrderDate);
GO

-- View 2: Doanh thu theo Danh mục & Khu vực
CREATE OR ALTER VIEW vw_DoanhThuTheoDanhMuc AS
SELECT
    r.RegionName,
    c.CategoryName,
    sc.SubCategoryName,
    COUNT(DISTINCT o.OrderID) AS SoDonHang,
    SUM(od.Quantity) AS TongSoLuong,
    CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu,
    CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
FROM OrderDetails od
INNER JOIN Orders o ON od.OrderID = o.OrderID
INNER JOIN States st ON o.StateID = st.StateID
INNER JOIN Regions r ON st.RegionID = r.RegionID
INNER JOIN Products p ON od.ProductID = p.ProductID
INNER JOIN SubCategories sc ON p.SubCategoryID = sc.SubCategoryID
INNER JOIN Categories c ON sc.CategoryID = c.CategoryID
GROUP BY r.RegionName, c.CategoryName, sc.SubCategoryName;
GO

-- View 3: Thống kê sản phẩm bán chạy & cảnh báo tồn kho
-- TrangThaiTon: 'Hết hàng' (= 0), 'Sắp hết' (< 50), 'Còn hàng' (>= 50)
CREATE OR ALTER VIEW vw_SanPhamVaTonKho AS
SELECT
    p.ProductID,
    p.ProductName,
    c.CategoryName,
    sc.SubCategoryName,
    p.UnitPrice,
    p.UnitsInStock,
    CASE
        WHEN p.UnitsInStock = 0  THEN N'Hết hàng'
        WHEN p.UnitsInStock < 50 THEN N'Sắp hết'
        ELSE N'Còn hàng'
    END AS TrangThaiTon,
    ISNULL(SUM(od.Quantity), 0) AS DaBan,
    CAST(ISNULL(SUM(od.Sales), 0) AS DECIMAL(18,2)) AS TongDoanhThu
FROM Products p
INNER JOIN SubCategories sc ON p.SubCategoryID = sc.SubCategoryID
INNER JOIN Categories c ON sc.CategoryID = c.CategoryID
LEFT JOIN OrderDetails od ON p.ProductID = od.ProductID
GROUP BY p.ProductID, p.ProductName, c.CategoryName, sc.SubCategoryName, p.UnitPrice, p.UnitsInStock;
GO


/* ============================================================
   2. FUNCTION (Hàm tính tổng giá trị một đơn hàng)
   ============================================================ */

CREATE OR ALTER FUNCTION fn_TinhTongTienDonHang (@OrderID VARCHAR(50))
RETURNS DECIMAL(18,2)
AS
BEGIN
    DECLARE @TongTien DECIMAL(18,2);
    SELECT @TongTien = ISNULL(SUM(Sales), 0)
    FROM OrderDetails
    WHERE OrderID = @OrderID;

    RETURN @TongTien;
END;
GO


/* ============================================================
   3. TRIGGERS (Tự động trừ, hoàn và điều chỉnh tồn kho)
   Quy ước: mỗi trigger gộp số lượng theo ProductID (GROUP BY) trước khi
   cập nhật, vì một lệnh INSERT/UPDATE/DELETE có thể chứa nhiều dòng cùng
   sản phẩm. Lỗi nghiệp vụ dùng THROW; XACT_ABORT ON làm giao dịch bị hủy.
   ============================================================ */

-- Trigger 1: Tự động trừ tồn kho khi thêm mới chi tiết đơn hàng
CREATE OR ALTER TRIGGER trg_TruTonKho_KhiDatHang
ON OrderDetails
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Can TABLE (ProductID VARCHAR(20) PRIMARY KEY, SoLuong INT NOT NULL);
    INSERT INTO @Can (ProductID, SoLuong)
    SELECT ProductID, SUM(Quantity) FROM inserted GROUP BY ProductID;

    -- Chặn nếu tổng số lượng đặt của một sản phẩm vượt tồn kho
    IF EXISTS (
        SELECT 1
        FROM Products p
        INNER JOIN @Can c ON p.ProductID = c.ProductID
        WHERE p.UnitsInStock < c.SoLuong
    )
        THROW 50101, N'Lỗi tồn kho: Số lượng đặt vượt quá số lượng còn trong kho!', 1;

    UPDATE p
    SET p.UnitsInStock = p.UnitsInStock - c.SoLuong
    FROM Products p
    INNER JOIN @Can c ON p.ProductID = c.ProductID;
END;
GO

-- Trigger 2: Tự động hoàn lại tồn kho khi xóa dòng chi tiết đơn hàng
CREATE OR ALTER TRIGGER trg_HoanTonKho_KhiXoaChiTiet
ON OrderDetails
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE p
    SET p.UnitsInStock = p.UnitsInStock + d.SoLuong
    FROM Products p
    INNER JOIN (SELECT ProductID, SUM(Quantity) AS SoLuong
                FROM deleted GROUP BY ProductID) d
            ON p.ProductID = d.ProductID;
END;
GO

-- Trigger 3: Điều chỉnh tồn kho khi sửa Quantity hoặc ProductID của dòng chi tiết
CREATE OR ALTER TRIGGER trg_DieuChinhTonKho_KhiSuaChiTiet
ON OrderDetails
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT (UPDATE(Quantity) OR UPDATE(ProductID)) RETURN;

    -- Chênh lệch tồn kho theo sản phẩm: số cũ (deleted) cộng lại, số mới (inserted) trừ đi
    DECLARE @ChenhLech TABLE (ProductID VARCHAR(20) PRIMARY KEY, Delta INT NOT NULL);
    INSERT INTO @ChenhLech (ProductID, Delta)
    SELECT ProductID, SUM(Delta)
    FROM (
        SELECT ProductID,  Quantity AS Delta FROM deleted
        UNION ALL
        SELECT ProductID, -Quantity AS Delta FROM inserted
    ) x
    GROUP BY ProductID
    HAVING SUM(Delta) <> 0;

    IF EXISTS (
        SELECT 1
        FROM Products p
        INNER JOIN @ChenhLech c ON p.ProductID = c.ProductID
        WHERE p.UnitsInStock + c.Delta < 0
    )
        THROW 50102, N'Lỗi tồn kho: Số lượng sau khi sửa vượt quá số lượng còn trong kho!', 1;

    UPDATE p
    SET p.UnitsInStock = p.UnitsInStock + c.Delta
    FROM Products p
    INNER JOIN @ChenhLech c ON p.ProductID = c.ProductID;
END;
GO


/* ============================================================
   4. STORED PROCEDURES - Nghiệp vụ tìm kiếm & giao dịch
   ============================================================ */

-- SP 1: Tìm kiếm & lọc đơn hàng đa tiêu chí, có SẮP XẾP và PHÂN TRANG
--   Cột sắp xếp hợp lệ: OrderDate, OrderID, CustomerName, TongTien. Thứ tự: ASC / DESC.
--   Cột TongSoDong (giống nhau ở mọi dòng) dùng để tính số trang trên giao diện.
CREATE OR ALTER PROCEDURE sp_TimKiemDonHang
    @TuKhoa     NVARCHAR(100) = NULL,     -- Tìm theo Mã đơn hoặc Tên khách hàng
    @Status     VARCHAR(50)   = NULL,     -- Lọc theo trạng thái đơn
    @RegionID   INT           = NULL,     -- Lọc theo khu vực
    @TuNgay     DATE          = NULL,
    @DenNgay    DATE          = NULL,
    @CategoryID INT           = NULL,     -- Lọc đơn có chứa hàng thuộc danh mục này
    @SapXepTheo VARCHAR(20)   = 'OrderDate',
    @ThuTu      VARCHAR(4)    = 'DESC',
    @Trang      INT           = 1,        -- Trang hiện tại (bắt đầu từ 1)
    @SoDong     INT           = 10        -- Số dòng mỗi trang (1 đến 100)
AS
BEGIN
    SET NOCOUNT ON;

    IF @Trang  IS NULL OR @Trang  < 1 SET @Trang  = 1;
    IF @SoDong IS NULL OR @SoDong < 1 SET @SoDong = 10;
    IF @SoDong > 100 SET @SoDong = 100;
    IF @SapXepTheo IS NULL OR @SapXepTheo NOT IN ('OrderDate', 'OrderID', 'CustomerName', 'TongTien')
        SET @SapXepTheo = 'OrderDate';
    IF @ThuTu IS NULL OR @ThuTu NOT IN ('ASC', 'DESC') SET @ThuTu = 'DESC';

    WITH kq AS (
        SELECT
            o.OrderID,
            o.OrderDate,
            o.ShipDate,
            o.Status,
            c.CustomerName,
            r.RegionName,
            st.StateName,
            o.ShipCity,
            dbo.fn_TinhTongTienDonHang(o.OrderID) AS TongTien
        FROM Orders o
        INNER JOIN Customers c ON o.CustomerID = c.CustomerID
        INNER JOIN States st ON o.StateID = st.StateID
        INNER JOIN Regions r ON st.RegionID = r.RegionID
        WHERE (@TuKhoa IS NULL OR o.OrderID LIKE '%' + @TuKhoa + '%' OR c.CustomerName LIKE N'%' + @TuKhoa + '%')
          AND (@Status IS NULL OR o.Status = @Status)
          AND (@RegionID IS NULL OR r.RegionID = @RegionID)
          AND (@TuNgay IS NULL OR o.OrderDate >= @TuNgay)
          AND (@DenNgay IS NULL OR o.OrderDate <= @DenNgay)
          AND (@CategoryID IS NULL OR EXISTS (
                SELECT 1
                FROM OrderDetails od
                INNER JOIN Products p ON od.ProductID = p.ProductID
                INNER JOIN SubCategories sc ON p.SubCategoryID = sc.SubCategoryID
                WHERE od.OrderID = o.OrderID AND sc.CategoryID = @CategoryID))
    )
    SELECT *, COUNT(*) OVER () AS TongSoDong
    FROM kq
    ORDER BY
        CASE WHEN @SapXepTheo = 'OrderDate'    AND @ThuTu = 'ASC'  THEN OrderDate    END ASC,
        CASE WHEN @SapXepTheo = 'OrderDate'    AND @ThuTu = 'DESC' THEN OrderDate    END DESC,
        CASE WHEN @SapXepTheo = 'OrderID'      AND @ThuTu = 'ASC'  THEN OrderID      END ASC,
        CASE WHEN @SapXepTheo = 'OrderID'      AND @ThuTu = 'DESC' THEN OrderID      END DESC,
        CASE WHEN @SapXepTheo = 'CustomerName' AND @ThuTu = 'ASC'  THEN CustomerName END ASC,
        CASE WHEN @SapXepTheo = 'CustomerName' AND @ThuTu = 'DESC' THEN CustomerName END DESC,
        CASE WHEN @SapXepTheo = 'TongTien'     AND @ThuTu = 'ASC'  THEN TongTien     END ASC,
        CASE WHEN @SapXepTheo = 'TongTien'     AND @ThuTu = 'DESC' THEN TongTien     END DESC,
        OrderID ASC                           -- khóa phụ để phân trang ổn định
    OFFSET (@Trang - 1) * @SoDong ROWS
    FETCH NEXT @SoDong ROWS ONLY;
END;
GO

-- SP 2: Thêm sản phẩm vào đơn hàng (Transaction, khóa dòng & kiểm tra tồn kho)
--   Việc TRỪ tồn kho do trigger trg_TruTonKho_KhiDatHang đảm nhiệm.
--   Lợi nhuận là ước tính tạm 20% doanh thu vì dữ liệu không có giá vốn.
CREATE OR ALTER PROCEDURE sp_ThemChiTietDonHang
    @OrderID VARCHAR(50),
    @ProductID VARCHAR(50),
    @Quantity INT,
    @Discount DECIMAL(5,2) = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF @Quantity IS NULL OR @Quantity <= 0
            THROW 50001, N'Số lượng phải lớn hơn 0!', 1;
        IF @Discount IS NULL OR @Discount < 0 OR @Discount > 1
            THROW 50002, N'Giảm giá phải nằm trong khoảng từ 0 đến 1!', 1;

        BEGIN TRANSACTION;

        DECLARE @UnitPrice DECIMAL(18,2), @TonKho INT;

        -- UPDLOCK + HOLDLOCK: giữ khóa đến hết giao dịch để hai người đặt cùng lúc không cùng vượt kiểm tra
        SELECT @UnitPrice = UnitPrice, @TonKho = UnitsInStock
        FROM Products WITH (UPDLOCK, HOLDLOCK)
        WHERE ProductID = @ProductID;

        IF @UnitPrice IS NULL
            THROW 50003, N'Không tìm thấy sản phẩm!', 1;
        IF @TonKho < @Quantity
            THROW 50004, N'Số lượng tồn kho không đủ để xuất hàng!', 1;
        IF EXISTS (SELECT 1 FROM OrderDetails WHERE OrderID = @OrderID AND ProductID = @ProductID)
            THROW 50005, N'Sản phẩm đã có trong đơn hàng. Hãy sửa số lượng thay vì thêm mới!', 1;

        DECLARE @Profit DECIMAL(18,2) = (@Quantity * @UnitPrice * (1 - @Discount)) * 0.2;

        INSERT INTO OrderDetails (OrderID, ProductID, Quantity, UnitPrice, Discount, Profit)
        VALUES (@OrderID, @ProductID, @Quantity, @UnitPrice, @Discount, @Profit);

        COMMIT TRANSACTION;
        PRINT N'Thêm chi tiết đơn hàng thành công!';
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO


/* ============================================================
   5. STORED PROCEDURES - Báo cáo (mỗi báo cáo có tham số lọc)
   ============================================================ */

-- Báo cáo 1: Doanh thu theo kỳ (ngày / tháng / quý / năm), lọc theo khoảng ngày và danh mục
CREATE OR ALTER PROCEDURE sp_BaoCaoDoanhThuTheoKy
    @TuNgay     DATE        = NULL,
    @DenNgay    DATE        = NULL,
    @KieuKy     VARCHAR(10) = 'MONTH',    -- DAY | MONTH | QUARTER | YEAR
    @CategoryID INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @KieuKy IS NULL OR @KieuKy NOT IN ('DAY', 'MONTH', 'QUARTER', 'YEAR')
        THROW 50010, N'KieuKy phải là DAY, MONTH, QUARTER hoặc YEAR!', 1;

    SELECT
        k.KyBaoCao,
        COUNT(DISTINCT o.OrderID) AS SoDonHang,
        SUM(od.Quantity) AS TongSoLuong,
        CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu,
        CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
    FROM Orders o
    INNER JOIN OrderDetails od ON o.OrderID = od.OrderID
    INNER JOIN Products p ON od.ProductID = p.ProductID
    INNER JOIN SubCategories sc ON p.SubCategoryID = sc.SubCategoryID
    CROSS APPLY (
        SELECT CASE @KieuKy
                   WHEN 'DAY'     THEN CONVERT(CHAR(10), o.OrderDate, 23)                 -- yyyy-mm-dd
                   WHEN 'MONTH'   THEN CONVERT(CHAR(7),  o.OrderDate, 23)                 -- yyyy-mm
                   WHEN 'QUARTER' THEN CONCAT(YEAR(o.OrderDate), '-Q', DATEPART(QUARTER, o.OrderDate))
                   ELSE CAST(YEAR(o.OrderDate) AS VARCHAR(4))
               END AS KyBaoCao
    ) k
    WHERE (@TuNgay IS NULL OR o.OrderDate >= @TuNgay)
      AND (@DenNgay IS NULL OR o.OrderDate <= @DenNgay)
      AND (@CategoryID IS NULL OR sc.CategoryID = @CategoryID)
    GROUP BY k.KyBaoCao
    ORDER BY k.KyBaoCao;
END;
GO

-- Báo cáo 2: Top N sản phẩm bán chạy (xếp theo doanh thu hoặc số lượng)
CREATE OR ALTER PROCEDURE sp_BaoCaoTopSanPham
    @TuNgay     DATE        = NULL,
    @DenNgay    DATE        = NULL,
    @Top        INT         = 10,
    @CategoryID INT         = NULL,
    @SapXepTheo VARCHAR(10) = 'DOANHTHU'   -- DOANHTHU | SOLUONG
AS
BEGIN
    SET NOCOUNT ON;

    IF @Top IS NULL OR @Top < 1 SET @Top = 10;

    SELECT TOP (@Top)
        p.ProductID,
        p.ProductName,
        c.CategoryName,
        SUM(od.Quantity) AS TongSoLuong,
        CAST(SUM(od.Sales)  AS DECIMAL(18,2)) AS TongDoanhThu,
        CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
    FROM OrderDetails od
    INNER JOIN Orders o ON od.OrderID = o.OrderID
    INNER JOIN Products p ON od.ProductID = p.ProductID
    INNER JOIN SubCategories sc ON p.SubCategoryID = sc.SubCategoryID
    INNER JOIN Categories c ON sc.CategoryID = c.CategoryID
    WHERE (@TuNgay IS NULL OR o.OrderDate >= @TuNgay)
      AND (@DenNgay IS NULL OR o.OrderDate <= @DenNgay)
      AND (@CategoryID IS NULL OR c.CategoryID = @CategoryID)
    GROUP BY p.ProductID, p.ProductName, c.CategoryName
    ORDER BY CASE WHEN @SapXepTheo = 'SOLUONG' THEN SUM(od.Quantity) END DESC,
             SUM(od.Sales) DESC;
END;
GO

-- Báo cáo 3: Top N khách hàng theo doanh thu
CREATE OR ALTER PROCEDURE sp_BaoCaoTopKhachHang
    @TuNgay  DATE = NULL,
    @DenNgay DATE = NULL,
    @Top     INT  = 10
AS
BEGIN
    SET NOCOUNT ON;

    IF @Top IS NULL OR @Top < 1 SET @Top = 10;

    SELECT TOP (@Top)
        c.CustomerID,
        c.CustomerName,
        sg.SegmentName,
        COUNT(DISTINCT o.OrderID) AS SoDonHang,
        CAST(SUM(od.Sales)  AS DECIMAL(18,2)) AS TongDoanhThu,
        CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
    FROM Customers c
    INNER JOIN Segments sg ON c.SegmentID = sg.SegmentID
    INNER JOIN Orders o ON o.CustomerID = c.CustomerID
    INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
    WHERE (@TuNgay IS NULL OR o.OrderDate >= @TuNgay)
      AND (@DenNgay IS NULL OR o.OrderDate <= @DenNgay)
    GROUP BY c.CustomerID, c.CustomerName, sg.SegmentName
    ORDER BY SUM(od.Sales) DESC;
END;
GO

-- Báo cáo 4 (Master-Detail): In hóa đơn. Trả về 2 tập kết quả:
--   (1) thông tin chung của đơn hàng, (2) các dòng chi tiết.
CREATE OR ALTER PROCEDURE sp_InHoaDon
    @OrderID VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM Orders WHERE OrderID = @OrderID)
        THROW 50020, N'Không tìm thấy đơn hàng!', 1;

    -- Master
    SELECT
        o.OrderID, o.OrderDate, o.ShipDate, o.Status,
        sm.ShipModeName,
        c.CustomerID, c.CustomerName, c.Email, c.Phone,
        o.ShipCity, st.StateName, o.PostalCode,
        dbo.fn_TinhTongTienDonHang(o.OrderID) AS TongTien
    FROM Orders o
    INNER JOIN Customers c ON o.CustomerID = c.CustomerID
    INNER JOIN ShipModes sm ON o.ShipModeID = sm.ShipModeID
    INNER JOIN States st ON o.StateID = st.StateID
    WHERE o.OrderID = @OrderID;

    -- Detail
    SELECT
        ROW_NUMBER() OVER (ORDER BY od.LineID) AS STT,
        od.ProductID,
        p.ProductName,
        od.Quantity,
        od.UnitPrice,
        od.Discount,
        od.Sales AS ThanhTien
    FROM OrderDetails od
    INNER JOIN Products p ON od.ProductID = p.ProductID
    WHERE od.OrderID = @OrderID
    ORDER BY od.LineID;
END;
GO


/* ============================================================
   6. KIỂM THỬ NHANH (bỏ dấu comment để chạy; ROLLBACK nên dữ liệu không đổi)
   ============================================================
BEGIN TRAN;
    -- Sản phẩm FUR-BO-10000112 chưa bán lần nào, tồn kho 104
    SELECT UnitsInStock AS TonTruoc FROM Products WHERE ProductID = 'FUR-BO-10000112';
    EXEC sp_ThemChiTietDonHang 'CA-2014-103800', 'FUR-BO-10000112', 10, 0;
    SELECT UnitsInStock AS TonSauKhiThem FROM Products WHERE ProductID = 'FUR-BO-10000112';   -- 94

    UPDATE OrderDetails SET Quantity = 4
    WHERE OrderID = 'CA-2014-103800' AND ProductID = 'FUR-BO-10000112';
    SELECT UnitsInStock AS TonSauKhiSua FROM Products WHERE ProductID = 'FUR-BO-10000112';    -- 100

    DELETE FROM OrderDetails
    WHERE OrderID = 'CA-2014-103800' AND ProductID = 'FUR-BO-10000112';
    SELECT UnitsInStock AS TonSauKhiXoa FROM Products WHERE ProductID = 'FUR-BO-10000112';    -- 104
ROLLBACK;

-- Thử vượt tồn kho (phải báo lỗi 50004):
-- EXEC sp_ThemChiTietDonHang 'CA-2014-103800', 'FUR-BO-10000112', 9999, 0;

-- Thử tìm kiếm có phân trang (trang 2, mỗi trang 5 đơn, sắp xếp theo tổng tiền giảm dần):
-- EXEC sp_TimKiemDonHang @Trang = 2, @SoDong = 5, @SapXepTheo = 'TongTien', @ThuTu = 'DESC';
-- EXEC sp_BaoCaoDoanhThuTheoKy @TuNgay = '2016-01-01', @DenNgay = '2016-12-31', @KieuKy = 'QUARTER';
-- EXEC sp_BaoCaoTopSanPham @Top = 5;
-- EXEC sp_InHoaDon 'CA-2014-103800';
*/
