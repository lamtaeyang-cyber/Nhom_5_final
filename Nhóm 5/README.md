# Đồ án cuối kỳ môn Cơ sở dữ liệu: Hệ thống quản lý bán hàng

Ứng dụng web quản lý bán hàng (sản phẩm, khách hàng, đơn hàng, báo cáo) dùng **Flask (Python)** và **SQL Server**.
Dữ liệu mẫu lấy từ bộ dữ liệu Sample Superstore đã được làm sạch và chuẩn hóa về 3NF.

## Thành viên và phân công

| Thành viên | Phần phụ trách |
|---|---|
| (điền tên) | (ví dụ: thiết kế CSDL, view, trigger, truy vấn) |
| (điền tên) | (ví dụ: form nhập liệu và CRUD) |
| (điền tên) | (ví dụ: báo cáo, biểu đồ, giao diện) |

## Cấu trúc thư mục

```
database/    Các file SQL, chạy theo thứ tự số
docs/        ERD, tài liệu chuẩn hóa, từ điển dữ liệu
scripts/     Script làm sạch dữ liệu gốc (tham khảo)
webapp/      Mã nguồn ứng dụng Flask
.env.example Mẫu cấu hình kết nối
requirements.txt
```

## Cài đặt

Cần cài sẵn:

1. **SQL Server** (bản Express là đủ) và **SQL Server Management Studio (SSMS)**.
2. **ODBC Driver 18 for SQL Server** (Microsoft cung cấp miễn phí). Tên driver phải khớp với `DB_DRIVER` trong `.env`.
3. **Python 3.10 trở lên**.

### Bước 1. Tạo database

Mở SSMS, kết nối vào SQL Server, rồi mở và chạy **lần lượt** các file sau trong thư mục `database/` (nhấn F5):

| Thứ tự | File | Tác dụng |
|---|---|---|
| 1 | `01_schema.sql` | Xóa database cũ (nếu có), tạo `Superstore_Nhom5`, các bảng và ràng buộc |
| 2 | `02_seed_data.sql` | Nạp dữ liệu mẫu và 4 tài khoản demo |
| 3 | `03_programmability.sql` | Tạo view, function, trigger, stored procedure |
| 4 | `04_queries.sql` | (Tùy chọn) Các câu truy vấn minh họa |

> **Cảnh báo:** `01_schema.sql` xóa toàn bộ dữ liệu cũ của database. Chỉ chạy khi muốn làm lại từ đầu.
> Nếu chỉ sửa view, procedure hoặc trigger, chạy riêng `03_programmability.sql` (không mất dữ liệu).
> Không chạy lại `02_seed_data.sql` sau khi đã có `03`, vì trigger tồn kho sẽ can thiệp. Muốn nạp lại dữ liệu thì chạy lại từ `01`.

Kiểm tra nhanh:

```sql
USE Superstore_Nhom5;
SELECT COUNT(*) FROM Orders;         -- 791
SELECT COUNT(*) FROM OrderDetails;   -- 1577
```

### Bước 2. Cấu hình kết nối

1. Sao chép `.env.example` thành `.env`.
2. Mở `.env` và sửa `DB_SERVER` cho đúng tên server trên máy bạn (xem ở cửa sổ kết nối của SSMS).
3. Chọn cách đăng nhập: Windows Authentication (`DB_TRUSTED=yes`) hoặc tài khoản SQL Server (`DB_TRUSTED=no`, điền `DB_USER`, `DB_PASSWORD`).

### Bước 3. Cài thư viện và chạy ứng dụng

```bash
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # macOS / Linux
pip install -r requirements.txt
cd webapp
flask --app app run --debug
```

Mở trình duyệt vào <http://127.0.0.1:5000>.

## Tài khoản demo

| Tên đăng nhập | Mật khẩu | Vai trò |
|---|---|---|
| admin | Admin@123 | Admin |
| manager | Staff@123 | User |
| staff01 | Staff@123 | User |
| staff02 | Staff@123 | User |

Mật khẩu trong database được lưu dạng băm, không lưu chữ thường. Định dạng:
`pbkdf2_sha256$<số vòng lặp>$<salt_hex>$<hash_hex>` (PBKDF2-HMAC-SHA256).

Ví dụ kiểm tra mật khẩu bằng Python:

```python
import hashlib, hmac

def kiem_tra_mat_khau(mat_khau, da_luu):
    _, so_vong, salt, hash_luu = da_luu.split("$")
    hash_moi = hashlib.pbkdf2_hmac("sha256", mat_khau.encode(), bytes.fromhex(salt), int(so_vong)).hex()
    return hmac.compare_digest(hash_moi, hash_luu)
```

## Quy ước làm việc nhóm

- Mọi thay đổi schema, view, procedure, trigger phải sửa **trong file `.sql`** rồi commit. Không sửa riêng lẻ trong SSMS, nếu không database của mỗi người sẽ lệch nhau.
- Không commit file `.env`, file `.bak` hoặc mật khẩu thật.
- Trước khi push: chạy lại `01` rồi `02` rồi `03` trên máy mình để chắc chắn script vẫn chạy được từ đầu.
