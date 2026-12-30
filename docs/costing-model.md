# Manufacturing Costing Model (Synthetic Worked Example)

> **Note:** All dimensions, GSM values, densities, and rupee rates below are **synthetic illustrative inputs** created for documentation. They do not represent JetLux's actual supplier bills, overhead rates, or pricing.

## Formula Structure

Every raw material supplier bills by weight (`₹/kg`), while inventory valuation uses area-normalized `₹/mm` (`width_mm × rate_per_mm × length_m`). The engine bridges the two using the identity `1 m × 1 m × 1 mm = 1 liter`:

1. **Fabric Weight (kg)** = `(width_mm + fab_allow_mm) × (length_m + len_allow_m) × ply_count × gsm_per_ply ÷ 1,000`
2. **Carcass Thickness (mm)** = `∑ (ply_count × ply_thk_mm)` *(computed dynamically, never hardcoded)*
3. **Skim Weight (kg)** = `(width_mm + fab_allow_mm) × (length_m + len_allow_m) × carcass_mm × skim_sg ÷ 1,000` *(optional toggle subtracts fabric weight to eliminate carcass overlap)*
4. **Cover Weight (kg)** = `(width_mm + cov_allow_mm) × (length_m + len_allow_m) × thickness_mm × cover_sg ÷ 1,000`
5. **Overhead (₹)** = `monthly_overhead_per_meter × finished_length_m` *(monthly expenses ÷ monthly output in linear meters)*
6. **Actual Rate per mm (`₹/mm`)** = `(Fabric Cost + Skim Cost + Cover Cost + Overhead) ÷ (width_mm × finished_length_m)`

## Synthetic Worked Example
**Assumed finished belt:** `1,000 mm × 100 m`, `3 ply`, `10 mm` nominal (`4.5 mm` top + `1.5 mm` bottom cover, `1.2 mm/ply` → `3.6 mm` carcass).  
**Allowances:** `+20 mm` fabric width, `+50 mm` cover width, `+2 m` production length.  
**Synthetic rates:** Fabric `0.35 kg/m²/ply` @ `₹250/kg`, Skim SG `1.20` @ `₹100/kg`, Cover SG `1.15` @ `₹120/kg`, Overhead `₹400/m`.

| Component | Calculation Basis | Weight (kg) | Rate | Cost (₹) |
| :--- | :--- | :---: | :---: | :---: |
| Fabric (3 plies) | `1,020 × 102 × 3 × 0.35 ÷ 1,000` | 109.2420 | ₹250/kg | ₹27,310.50 |
| Skim Compound | `1,020 × 102 × 3.6 × 1.20 ÷ 1,000` | 449.4528 | ₹100/kg | ₹44,945.28 |
| Top Cover | `1,050 × 102 × 4.5 × 1.15 ÷ 1,000` | 554.2425 | — | — |
| Bottom Cover | `1,050 × 102 × 1.5 × 1.15 ÷ 1,000` | 184.7475 | — | — |
| Cover Total | `Top + Bottom` | 738.9900 | ₹120/kg | ₹88,678.80 |
| **Raw Material Subtotal** | *Fabric + Skim + Cover* | **1,297.6848** | — | **₹1,60,934.58** |
| **Overhead** | `₹400/m × 100 m` (finished length) | — | ₹400/m | **₹40,000.00** |
| **Grand Total** | *RM + Overhead* | — | — | **₹2,00,934.58** |

- **Effective `actual_rate_per_mm`:** `₹2,00,934.58 ÷ (1,000 × 100)` = **`₹2.009346 / mm`** (`numeric(14,6)`)
- **Theoretical finished belt weight:** `1,000 × 10 × 100 × 1.20 ÷ 1,000` = **`1,200.00 kg`** (the `97.68 kg` gap vs. raw inputs reflects width/length trim allowances and optional fabric-inside-carcass overlap; subtracting fabric weight from skim reduces skim cost by `₹10,924.20`).

## Proportional Cut & Width-Split Conservation
Using the synthetic roll above (`₹2,00,934.58` exact, `₹2.0093458/mm` unrounded):
- **Sell `20 m` (full width):** COGS = `₹40,186.92`, Remaining `80 m` = `₹1,60,747.66` (`Sum = ₹2,00,934.58`)
- **Split remaining `80 m` into `400 mm` + `600 mm`:** `₹64,299.07` + `₹96,448.60` (`₹0.01` rounding residual at 2 decimals)

## Key Analytical Insights Built Into the App
1. **Per-meter overhead penalizes narrow widths:** `₹400/m` equals **`₹0.8000/mm`** on a `500 mm` belt, **`₹0.4000/mm`** at `1,000 mm`, and **`₹0.2667/mm`** at `1,500 mm`—so the UI flags rolls whose actual cost exceeds the Rate Card benchmark.
2. **Default-rate guardrails prevent silent mispricing:** Inline warnings flag mismatches between belt grade and cover rate, rating and per-ply GSM, or `carcass + top + bottom` vs. nominal thickness (`> ±0.5 mm`).
3. **Spreadsheet bugs eliminated:** Multi-row JSONB arrays replace single-row Excel formulas; explicit `TOP`/`BOT` labels prevent duplicate-side errors; and a mandatory Grand Total always combines Fabric + Skim + Cover + Overhead.
