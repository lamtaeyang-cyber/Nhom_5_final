"""Lam sach Superstore va tach thanh cac bang 3NF (CSV trung gian).
Chay: python3 build_dataset.py <superstore.csv> <thu_muc_ra>
"""
import sys, re, random
import pandas as pd

SRC, OUT = sys.argv[1], sys.argv[2]
SEED = 2026
random.seed(SEED)
df = pd.read_csv(SRC, encoding="cp1252")

# ---------- 1. Lam sach ----------
df["Postal Code"] = df["Postal Code"].astype(str).str.zfill(5)            # mat so 0 dau
df["Order Date"] = pd.to_datetime(df["Order Date"], format="%m/%d/%Y")    # m/d/yyyy -> DATE
df["Ship Date"] = pd.to_datetime(df["Ship Date"], format="%m/%d/%Y")
for c in df.select_dtypes("object").columns:
    df[c] = df[c].str.strip()

# Product ID co nhieu ten -> chon ten xuat hien nhieu nhat
best_name = (df.groupby("Product ID")["Product Name"]
               .agg(lambda s: s.value_counts().index[0]))
df["Product Name"] = df["Product ID"].map(best_name)

# don gia tai thoi diem ban
df["UnitPrice"] = (df["Sales"] / (df["Quantity"] * (1 - df["Discount"]))).round(2)

# gop 8 cap (Order, Product) bi lap
agg = {"Quantity": "sum", "Sales": "sum", "Profit": "sum"}
keep = [c for c in df.columns if c not in agg]
lines = (df.groupby(["Order ID", "Product ID"], as_index=False)
           .agg({**agg, **{c: "first" for c in keep if c not in ("Order ID", "Product ID")}}))

# ---------- 2. Chon mau: 120 khach + toan bo don cua ho ----------
all_cust = sorted(lines["Customer ID"].unique())
sample_cust = set(random.sample(all_cust, 120))
s = lines[lines["Customer ID"].isin(sample_cust)].copy()
rest_cust = [c for c in all_cust if c not in sample_cust]
noorder_cust = set(random.sample(rest_cust, 30))            # khach da dang ky, chua mua

# san pham ban duoc + 40 san pham chua tung ban (lay tu danh muc that)
sold = set(s["Product ID"])
unsold_pool = sorted(set(lines["Product ID"]) - sold)
unsold = set(random.sample(unsold_pool, 40))
prod_ids = sorted(sold | unsold)

# ---------- 3. Tach bang ----------
cust_all = df.drop_duplicates("Customer ID").set_index("Customer ID")
cust_ids = sorted(sample_cust | noorder_cust)

segments = sorted(df["Segment"].unique())
seg_id = {n: i + 1 for i, n in enumerate(segments)}
regions = sorted(df["Region"].unique()); reg_id = {n: i + 1 for i, n in enumerate(regions)}
states_df = df[["State", "Region"]].drop_duplicates().sort_values("State")
state_id = {n: i + 1 for i, n in enumerate(states_df["State"])}
shipmodes = ["Same Day", "First Class", "Second Class", "Standard Class"]
sm_id = {n: i + 1 for i, n in enumerate(shipmodes)}
cats = sorted(df["Category"].unique()); cat_id = {n: i + 1 for i, n in enumerate(cats)}
sub_df = df[["Sub-Category", "Category"]].drop_duplicates().sort_values(["Category", "Sub-Category"])
sub_id = {n: i + 1 for i, n in enumerate(sub_df["Sub-Category"])}

# nha cung cap (DU LIEU TU TAO - file goc khong co)
sup_names = ["Midland Furniture Co.", "Harbor Office Supply", "Summit Paper & Print", "Brightline Technology",
             "Cedar Storage Systems", "Pioneer Stationery", "Atlas Electronics Distribution", "Lakeside Home & Office"]
sup_rows = []
for i, n in enumerate(sup_names, 1):
    slug = re.sub(r"[^a-z]+", "", n.lower().split()[0])
    sup_rows.append((i, n, f"sales@{slug}.example.com", f"312-555-01{10 + i:02d}"))
subs = list(sub_df["Sub-Category"])
sub_sup = {sc: 1 + (i % len(sup_names)) for i, sc in enumerate(subs)}   # moi sub-category -> 1 nha cung cap

pinfo = (df.drop_duplicates("Product ID").set_index("Product ID"))
price = (df.assign(P=df["UnitPrice"]).groupby("Product ID")["P"].median().round(2))
rows = []
for pid in prod_ids:
    r = pinfo.loc[pid]
    rows.append((pid, best_name[pid], sub_id[r["Sub-Category"]], sub_sup[r["Sub-Category"]],
                 float(price[pid]), random.randint(30, 250)))     # ton kho: du lieu tu tao
products = pd.DataFrame(rows, columns=["ProductID", "ProductName", "SubCategoryID", "SupplierID", "UnitPrice", "UnitsInStock"])

# khach hang (email/phone TU TAO de co du lieu cho form validation)
def mk_email(name, cid):
    base = re.sub(r"[^a-z ]", "", name.lower()).split()
    return f"{base[0]}.{base[-1]}.{cid[-5:]}@example.com"
crow = []
for cid in cust_ids:
    r = cust_all.loc[cid]
    crow.append((cid, r["Customer Name"], seg_id[r["Segment"]], mk_email(r["Customer Name"], cid),
                 f"{random.choice([212,312,415,617,206,303,404])}-555-01{random.randint(0,99):02d}"))
customers = pd.DataFrame(crow, columns=["CustomerID", "CustomerName", "SegmentID", "Email", "Phone"])

o = s.drop_duplicates("Order ID").sort_values("Order Date")
orders = pd.DataFrame({
    "OrderID": o["Order ID"], "CustomerID": o["Customer ID"], "OrderDate": o["Order Date"].dt.strftime("%Y-%m-%d"),
    "ShipDate": o["Ship Date"].dt.strftime("%Y-%m-%d"), "ShipModeID": o["Ship Mode"].map(sm_id),
    "ShipCity": o["City"], "StateID": o["State"].map(state_id), "PostalCode": o["Postal Code"],
    "Status": "Delivered"})

d = s.sort_values(["Order ID", "Product ID"]).reset_index(drop=True)
details = pd.DataFrame({
    "LineID": range(1, len(d) + 1), "OrderID": d["Order ID"], "ProductID": d["Product ID"],
    "Quantity": d["Quantity"], "UnitPrice": d["UnitPrice"], "Discount": d["Discount"], "Profit": d["Profit"].round(4)})

tables = {
 "Regions": pd.DataFrame([(v, k) for k, v in reg_id.items()], columns=["RegionID", "RegionName"]),
 "States": pd.DataFrame([(state_id[r.State], r.State, reg_id[r.Region]) for r in states_df.itertuples()], columns=["StateID", "StateName", "RegionID"]),
 "Segments": pd.DataFrame([(v, k) for k, v in seg_id.items()], columns=["SegmentID", "SegmentName"]),
 "ShipModes": pd.DataFrame([(v, k) for k, v in sm_id.items()], columns=["ShipModeID", "ShipModeName"]),
 "Categories": pd.DataFrame([(v, k) for k, v in cat_id.items()], columns=["CategoryID", "CategoryName"]),
 "SubCategories": pd.DataFrame([(sub_id[r[0]], cat_id[r[1]], r[0]) for r in sub_df.itertuples(index=False)], columns=["SubCategoryID", "CategoryID", "SubCategoryName"]),
 "Suppliers": pd.DataFrame(sup_rows, columns=["SupplierID", "SupplierName", "Email", "Phone"]),
 "Products": products, "Customers": customers, "Orders": orders, "OrderDetails": details,
}
import os; os.makedirs(OUT, exist_ok=True)
for n, t in tables.items():
    t.to_csv(f"{OUT}/{n}.csv", index=False, encoding="utf-8")
    print(f"{n:14s}{len(t):6d} dong")
