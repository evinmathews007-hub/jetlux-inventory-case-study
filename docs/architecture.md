# System Architecture & RBAC Design

## Core Data Model

| Table | Purpose |
| :--- | :--- |
| `stock_items` | Master roll inventory with dimensions (`width_mm`, `length_m`, `thickness_mm`, `ply`, `strength`), lineage (`parent_stock_item_id`), status, and cost snapshot (`cost_type`, `cost_source`, `actual_rate_per_mm`, `job_card_id`) |
| `stock_operations` | Groups related stock events (e.g., `ADD_ROLL`, `CUT_AND_SELL`) |
| `stock_movements` | Immutable-style audit trail per roll (`CREATED`, `LENGTH_REDUCED`, `MARKED_SOLD`) |
| `sale_allocations` | Links sold quantities back to source rolls for auditability and restoration |
| `stock_returns` | Tracks returned rolls tied to prior records |
| `valuation_rate_cards` | Reference catalog rates (`belt_type`, `strength`, `ply`, `thickness_mm`, `rate_per_mm`) |
| `valuation_settings` | Editable fallback adjustment rules (`+ply`, `+cover mm`, minimum floor) |
| `job_cards` | Production specs (JSONB multi-row fabric/cover inputs), user-entered overhead, and locked calculated cost snapshots |
| `job_card_defaults` | Single-row editable defaults for new Job Cards (GSM tiers, trim allowances, compound defaults) |

## Role-Based Access Control (Database Layer)

All policies evaluate PostgreSQL helper predicates (`is_admin()`, `is_admin_or_manager()`, `is_staff()`) rather than relying solely on frontend conditionals.

| Capability | `admin` | `manager` | `staff` |
| :--- | :---: | :---: | :---: |
| Stock & Daily Operations (`Cut & Sell`, `Width Split`, `Sales`) | Full | Full | Full |
| View Valuation & Official Rate Card | Yes | Yes | View only |
| Add / Edit Official Rate Card & Adjustment Rules | Yes | Yes | No |
| Delete Rate Card Rows | Yes | No | No |
| Create / Edit `DRAFT` Job Cards & Complete to Stock (via RPC) | Yes | Yes | Yes |
| Edit `job_card_defaults` | Yes | Yes | View only |
| Edit `COMPLETED` Job Cards / Override Locked Costs | Yes | No | No |
| Delete `CREATED`-only Typo Rolls (`delete_stock_roll` RPC) | Yes | No | No |

## Key Engineering Decisions & Edge Cases Solved

### 1. Deleting Typo Entries Without Weakening the Audit Log
Every new roll generates a `CREATED` entry in `stock_movements`, protected by a foreign key (`NO ACTION`). Directly granting clients `DELETE` on `stock_movements` would expose historical movement records to accidental removal.

**Fix:** An admin-only `SECURITY DEFINER` RPC (`delete_stock_roll`) locks the roll row (`FOR UPDATE`), verifies it is still `AVAILABLE` with zero sales, returns, child rolls, Job Card links, or non-`CREATED` movement logs, and atomically removes the `CREATED` log and roll together. Anything with real history fails cleanly and directs the user to **Convert to Scrap**.

### 2. Server-Side Job Card Costing & Roll Creation
Rather than trusting client-computed totals, `job_cards` only allows direct client inserts/updates while `status = 'DRAFT'`. Finalizing a card runs `complete_job_card` (atomic RPC), which:
1. Recomputes fabric, skim, cover, overhead, `actual_total_cost`, and `actual_rate_per_mm` server-side.
2. Either inserts a new `AVAILABLE` roll (auto-numbered via `roll_code_seq`) with `ADD_ROLL` + `CREATED` logs, or links an existing `AVAILABLE` roll.
3. Snapshots `cost_type = 'actual'`, `cost_source = 'job_card'`, and the exact `overhead_per_m_used` onto both records so future changes to monthly overhead never rewrite historical stock values.

### 3. Proportional Cost Conservation Across Cuts & Splits
When a roll is cut by length or split by width, child rolls inherit `job_card_id`, `cost_source`, `cost_type`, and `actual_rate_per_mm`. Because valuation uses `width_mm * actual_rate_per_mm * length_m`, total inventory value and Cost of Goods Sold stay conserved across every downstream operation.
