USE Superstore_Nhom5;
GO

/* ============================================================
   04_queries.sql: các câu truy vấn minh họa cho báo cáo (chạy sau 03)
   Mỗi câu ghi rõ kỹ thuật sử dụng. Có 13 câu, gồm: JOIN ≥ 3 bảng, GROUP BY + HAVING,
   subquery, hàm tổng hợp, LEFT JOIN tìm bản ghi không hoạt động.
   ============================================================ */

-- ------------------------------------------------------------
-- Câu 1. Danh sách chi tiết đơn hàng (JOIN 6 bảng)
-- Kỹ thuật: JOIN nhiều bảng (≥ 3 bảng), ORDER BY
-- Ý nghĩa : Ghép đơn hàng, khách hàng, dòng chi tiết, sản phẩm, nhóm hàng con và nhóm hàng để xem 20 dòng bán gần nhất. Dùng cho trang chi tiết đơn.
-- ------------------------------------------------------------
SELECT TOP 20
    o.OrderID, o.OrderDate, c.CustomerName, p.ProductName,
    cat.CategoryName, od.Quantity, od.UnitPrice, od.Sales
FROM Orders o
INNER JOIN Customers c     ON o.CustomerID = c.CustomerID
INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
INNER JOIN Products p      ON p.ProductID = od.ProductID
INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
INNER JOIN Categories cat  ON cat.CategoryID = sc.CategoryID
ORDER BY o.OrderDate DESC, o.OrderID, od.LineID;
GO

-- ------------------------------------------------------------
-- Câu 2. Khách hàng có tổng doanh thu trên 5.000
-- Kỹ thuật: GROUP BY kết hợp HAVING, hàm tổng hợp SUM và COUNT
-- Ý nghĩa : Gom theo khách hàng rồi chỉ giữ nhóm có tổng mua lớn. HAVING lọc sau khi gom nhóm, khác với WHERE lọc trước khi gom.
-- ------------------------------------------------------------
SELECT c.CustomerID, c.CustomerName,
       COUNT(DISTINCT o.OrderID) AS SoDonHang,
       CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu
FROM Customers c
INNER JOIN Orders o        ON o.CustomerID = c.CustomerID
INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
GROUP BY c.CustomerID, c.CustomerName
HAVING SUM(od.Sales) > 5000
ORDER BY TongDoanhThu DESC;
GO

-- ------------------------------------------------------------
-- Câu 3. Thống kê theo nhóm hàng với đủ 5 hàm tổng hợp
-- Kỹ thuật: Hàm tổng hợp COUNT, SUM, AVG, MAX, MIN
-- Ý nghĩa : Với mỗi nhóm hàng: số dòng bán, tổng doanh thu, doanh thu trung bình, lớn nhất và nhỏ nhất của một dòng chi tiết.
-- ------------------------------------------------------------
SELECT cat.CategoryName,
       COUNT(*) AS SoDongBan,
       CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu,
       CAST(AVG(od.Sales) AS DECIMAL(18,2)) AS DoanhThuTrungBinhMoiDong,
       MAX(od.Sales) AS DongLonNhat,
       MIN(od.Sales) AS DongNhoNhat
FROM OrderDetails od
INNER JOIN Products p       ON p.ProductID = od.ProductID
INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
INNER JOIN Categories cat   ON cat.CategoryID = sc.CategoryID
GROUP BY cat.CategoryName
ORDER BY TongDoanhThu DESC;
GO

-- ------------------------------------------------------------
-- Câu 4. Đơn hàng có giá trị lớn hơn mức trung bình
-- Kỹ thuật: Truy vấn lồng (subquery) trong HAVING, subquery trong FROM
-- Ý nghĩa : Subquery bên trong tính giá trị trung bình của mọi đơn, truy vấn ngoài chỉ giữ các đơn vượt mức đó.
-- ------------------------------------------------------------
SELECT o.OrderID, o.OrderDate,
       CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongTien
FROM Orders o
INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
GROUP BY o.OrderID, o.OrderDate
HAVING SUM(od.Sales) > (
    SELECT AVG(t.Tong)
    FROM (SELECT SUM(Sales) AS Tong FROM OrderDetails GROUP BY OrderID) t
)
ORDER BY TongTien DESC;
GO

-- ------------------------------------------------------------
-- Câu 5. Sản phẩm có giá niêm yết cao hơn mức trung bình của nhóm hàng con
-- Kỹ thuật: Truy vấn lồng tương quan (correlated subquery)
-- Ý nghĩa : Subquery tham chiếu đến sản phẩm của truy vấn ngoài nên được tính lại cho từng sản phẩm.
-- ------------------------------------------------------------
SELECT p.ProductID, p.ProductName, sc.SubCategoryName, p.UnitPrice
FROM Products p
INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
WHERE p.UnitPrice > (
    SELECT AVG(p2.UnitPrice)
    FROM Products p2
    WHERE p2.SubCategoryID = p.SubCategoryID
)
ORDER BY sc.SubCategoryName, p.UnitPrice DESC;
GO

-- ------------------------------------------------------------
-- Câu 6. Khách hàng chưa từng mua hàng
-- Kỹ thuật: LEFT JOIN kết hợp IS NULL để tìm bản ghi không có hoạt động
-- Ý nghĩa : LEFT JOIN giữ lại mọi khách hàng. Khách nào không có đơn thì cột của Orders là NULL. Dùng cho báo cáo chăm sóc khách hàng.
-- ------------------------------------------------------------
SELECT c.CustomerID, c.CustomerName, c.Email, sg.SegmentName
FROM Customers c
INNER JOIN Segments sg ON sg.SegmentID = c.SegmentID
LEFT JOIN Orders o ON o.CustomerID = c.CustomerID
WHERE o.OrderID IS NULL
ORDER BY c.CustomerName;
GO

-- ------------------------------------------------------------
-- Câu 7. Sản phẩm chưa bán được lần nào kèm tồn kho
-- Kỹ thuật: LEFT JOIN kết hợp IS NULL (nhiều bảng)
-- Ý nghĩa : Tìm hàng tồn chưa có giao dịch, kèm nhóm hàng và nhà cung cấp để bộ phận mua hàng quyết định.
-- ------------------------------------------------------------
SELECT p.ProductID, p.ProductName, cat.CategoryName, s.SupplierName,
       p.UnitPrice, p.UnitsInStock
FROM Products p
INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
INNER JOIN Categories cat   ON cat.CategoryID = sc.CategoryID
INNER JOIN Suppliers s      ON s.SupplierID = p.SupplierID
LEFT JOIN OrderDetails od   ON od.ProductID = p.ProductID
WHERE od.LineID IS NULL
ORDER BY cat.CategoryName, p.ProductName;
GO

-- ------------------------------------------------------------
-- Câu 8. Doanh thu và lợi nhuận theo năm và quý
-- Kỹ thuật: GROUP BY nhiều cột với hàm ngày tháng YEAR, DATEPART
-- Ý nghĩa : Báo cáo xu hướng theo thời gian, làm dữ liệu cho biểu đồ đường hoặc cột.
-- ------------------------------------------------------------
SELECT YEAR(o.OrderDate) AS Nam,
       DATEPART(QUARTER, o.OrderDate) AS Quy,
       COUNT(DISTINCT o.OrderID) AS SoDonHang,
       CAST(SUM(od.Sales)  AS DECIMAL(18,2)) AS DoanhThu,
       CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS LoiNhuan
FROM Orders o
INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
GROUP BY YEAR(o.OrderDate), DATEPART(QUARTER, o.OrderDate)
ORDER BY Nam, Quy;
GO

-- ------------------------------------------------------------
-- Câu 9. Top 5 sản phẩm bán chạy nhất theo số lượng
-- Kỹ thuật: TOP N với ORDER BY, GROUP BY, JOIN
-- Ý nghĩa : Báo cáo Top N. Khi số lượng bằng nhau thì xếp theo doanh thu.
-- ------------------------------------------------------------
SELECT TOP 5
    p.ProductID, p.ProductName,
    SUM(od.Quantity) AS TongSoLuong,
    CAST(SUM(od.Sales) AS DECIMAL(18,2)) AS TongDoanhThu
FROM OrderDetails od
INNER JOIN Products p ON p.ProductID = od.ProductID
GROUP BY p.ProductID, p.ProductName
ORDER BY TongSoLuong DESC, TongDoanhThu DESC;
GO

-- ------------------------------------------------------------
-- Câu 10. Nhóm hàng con đang bán lỗ
-- Kỹ thuật: GROUP BY kết hợp HAVING với điều kiện trên tổng âm
-- Ý nghĩa : Tìm nhóm hàng con có tổng lợi nhuận âm, thường do giảm giá quá sâu.
-- ------------------------------------------------------------
SELECT sc.SubCategoryName,
       COUNT(*) AS SoDongBan,
       CAST(AVG(od.Discount) AS DECIMAL(5,2)) AS GiamGiaTrungBinh,
       CAST(SUM(od.Profit) AS DECIMAL(18,2)) AS TongLoiNhuan
FROM OrderDetails od
INNER JOIN Products p       ON p.ProductID = od.ProductID
INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
GROUP BY sc.SubCategoryName
HAVING SUM(od.Profit) < 0
ORDER BY TongLoiNhuan;
GO

-- ------------------------------------------------------------
-- Câu 11. Thời gian giao hàng trung bình theo hình thức vận chuyển
-- Kỹ thuật: Hàm ngày tháng DATEDIFF kết hợp AVG, MIN, MAX
-- Ý nghĩa : Đánh giá chất lượng vận chuyển: số ngày từ lúc đặt đến lúc giao.
-- ------------------------------------------------------------
SELECT sm.ShipModeName,
       COUNT(*) AS SoDon,
       CAST(AVG(CAST(DATEDIFF(DAY, o.OrderDate, o.ShipDate) AS DECIMAL(5,2))) AS DECIMAL(5,2)) AS SoNgayTrungBinh,
       MIN(DATEDIFF(DAY, o.OrderDate, o.ShipDate)) AS NhanhNhat,
       MAX(DATEDIFF(DAY, o.OrderDate, o.ShipDate)) AS ChamNhat
FROM Orders o
INNER JOIN ShipModes sm ON sm.ShipModeID = o.ShipModeID
WHERE o.ShipDate IS NOT NULL
GROUP BY sm.ShipModeName
ORDER BY SoNgayTrungBinh;
GO

-- ------------------------------------------------------------
-- Câu 12. Khách hàng từng nhận đơn giảm giá từ 50% trở lên
-- Kỹ thuật: Truy vấn lồng với EXISTS
-- Ý nghĩa : EXISTS dừng ngay khi tìm thấy một dòng thỏa điều kiện, thường hiệu quả hơn IN trên bảng lớn.
-- ------------------------------------------------------------
SELECT c.CustomerID, c.CustomerName
FROM Customers c
WHERE EXISTS (
    SELECT 1
    FROM Orders o
    INNER JOIN OrderDetails od ON od.OrderID = o.OrderID
    WHERE o.CustomerID = c.CustomerID AND od.Discount >= 0.5
)
ORDER BY c.CustomerName;
GO

-- ------------------------------------------------------------
-- Câu 13. Sản phẩm doanh thu cao nhất trong mỗi nhóm hàng
-- Kỹ thuật: CTE (WITH) và hàm xếp hạng ROW_NUMBER() OVER (PARTITION BY ...)
-- Ý nghĩa : CTE tính doanh thu từng sản phẩm, hàm cửa sổ đánh số thứ hạng trong từng nhóm hàng và lấy hạng 1.
-- ------------------------------------------------------------
WITH DoanhThuSP AS (
    SELECT cat.CategoryName, p.ProductID, p.ProductName,
           SUM(od.Sales) AS TongDoanhThu,
           ROW_NUMBER() OVER (PARTITION BY cat.CategoryName ORDER BY SUM(od.Sales) DESC) AS XepHang
    FROM OrderDetails od
    INNER JOIN Products p       ON p.ProductID = od.ProductID
    INNER JOIN SubCategories sc ON sc.SubCategoryID = p.SubCategoryID
    INNER JOIN Categories cat   ON cat.CategoryID = sc.CategoryID
    GROUP BY cat.CategoryName, p.ProductID, p.ProductName
)
SELECT CategoryName, ProductID, ProductName,
       CAST(TongDoanhThu AS DECIMAL(18,2)) AS TongDoanhThu
FROM DoanhThuSP
WHERE XepHang = 1
ORDER BY CategoryName;
GO
