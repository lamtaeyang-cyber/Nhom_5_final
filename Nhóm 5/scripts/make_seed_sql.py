"""Doc cac CSV da lam sach -> sinh 02_seed_data.sql (INSERT theo lo 500 dong)."""
import sys, pandas as pd
DATA, OUT = sys.argv[1], sys.argv[2]
IDENT = {"Regions","States","Segments","ShipModes","Categories","SubCategories","Suppliers","OrderDetails"}
ORDER = ["Regions","States","Segments","ShipModes","Categories","SubCategories","Suppliers",
         "Products","Customers","Orders","OrderDetails"]
STR_COLS = {"Orders":{"PostalCode"}}
def lit(v, is_str):
    if is_str: return "N'" + str(v).replace("'", "''") + "'"
    return str(v)
with open(OUT, "w", encoding="utf-8-sig") as f:
    f.write("/* File 02: du lieu mau (sinh tu scripts/build_dataset.py) */\nUSE Superstore_Nhom5;\nGO\nSET NOCOUNT ON;\nGO\n")
    for t in ORDER:
        df = pd.read_csv(f"{DATA}/{t}.csv", dtype={"PostalCode":str})
        cols = list(df.columns)
        strc = {c for c in cols if df[c].dtype == object or str(df[c].dtype).startswith("str")}
        if t in IDENT: f.write(f"SET IDENTITY_INSERT {t} ON;\n")
        for i in range(0, len(df), 500):
            chunk = df.iloc[i:i+500]
            f.write(f"INSERT INTO {t} ({', '.join(cols)}) VALUES\n")
            f.write(",\n".join("(" + ", ".join(lit(r[c], c in strc) for c in cols) + ")" for _, r in chunk.iterrows()))
            f.write(";\n")
        if t in IDENT: f.write(f"SET IDENTITY_INSERT {t} OFF;\n")
        f.write("GO\n")
    f.write("PRINT N'Nap du lieu xong.';\nGO\n")
