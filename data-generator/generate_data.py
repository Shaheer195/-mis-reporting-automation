import calendar, os
import numpy as np
import pandas as pd

rng = np.random.default_rng(7)
os.makedirs('monthly_sales', exist_ok=True)

stores = ['KOC', 'KZH', 'TCR', 'TVM', 'KNR']
cats = {'Electronics': (2500, 40000), 'Clothing': (400, 4000),
        'Grocery': (50, 1500), 'Home': (300, 8000)}
oid = 1

for m in range(1, 12):
    n = int(rng.integers(900, 1300))
    cat = rng.choice(list(cats), n)
    days = calendar.monthrange(2026, m)[1]
    df = pd.DataFrame({
        'OrderID': range(oid, oid + n),
        'OrderDate': [f'2026-{m:02d}-{int(rng.integers(1, days + 1)):02d}' for _ in range(n)],
        'StoreCode': rng.choice(stores, n),
        'Category': cat,
        'Quantity': rng.integers(1, 5, n),
        'UnitPrice': [round(float(rng.uniform(*cats[c])), 2) for c in cat],
        'Discount': rng.choice([0, 0.05, 0.1, 0.2], n),
        'Returned': rng.choice(['Y', 'N'], n, p=[0.06, 0.94]),
    })
    oid += n
    df = pd.concat([df, df.sample(5, random_state=m)], ignore_index=True)
    df.loc[df.sample(8, random_state=m + 50).index, 'StoreCode'] = ' koc '
    df.to_csv(f'monthly_sales/sales_2026_{m:02d}.csv', index=False)

rows = [(f'2026-{m:02d}-01', s, int(rng.integers(3_200_000, 4_600_000)))
        for m in range(1, 12) for s in stores]
pd.DataFrame(rows, columns=['MonthStart', 'StoreCode', 'SalesTarget']).to_csv('targets.csv', index=False)

pd.DataFrame({'StoreCode': stores,
              'StoreName': ['Kochi', 'Kozhikode', 'Thrissur', 'Trivandrum', 'Kannur'],
              'Region': ['Central', 'North', 'Central', 'South', 'North']}).to_csv('stores.csv', index=False)

print('Done. Files created in', os.getcwd())
