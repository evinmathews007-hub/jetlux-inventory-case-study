# JetLux Inventory & Costing System — Engineering Case Study

A sanitized architecture and costing case study for a production full-stack inventory, cutting/splitting, sales, and manufacturing cost-tracking web application built for **JetLux Conveyors**.

> **Confidentiality notice:** Production source code, database keys, customer records, real roll data, and actual supplier/overhead rates are kept private. All sample dimensions and rupee figures in this repository are **synthetic** and included solely to demonstrate system design and mathematical integrity.

---

## The Problem
Industrial conveyor belt inventory is harder to manage than standard SKU stock:
- A single master roll can be **cut by length** for an order, **split by width** into multiple narrower rolls, or converted to **scrap**—and every child roll needs traceable lineage and proportional cost.
- Existing manufacturing **Job Card spreadsheets** relied on fragile cell references, hardcoded leftover values, and omitted combined raw-material grand totals.
- Floor staff needed fast daily workflows without accidentally deleting sales history or altering locked manufacturing costs or rate cards.

## Solution Overview
A role-based web application backed by **PostgreSQL (Supabase)** with **Row-Level Security (RLS)** and atomic **PL/pgSQL RPC functions** for every multi-table mutation.

- **Phase 1 (Shipped):** Role-based stock management (`AVAILABLE`, `SPLIT`, `SOLD`, `SCRAP`), `Cut & Sell` and `Width Split` workflows, customer & sales tracking, sale restoration, rate-card fallback valuation, and safe deletion guards.
- **Phase 2 (In Rollout):** Digitized **Job Card** costing engine transitioning newly manufactured rolls from static Rate Card estimates to actual manufacturing cost (`Fabric + Skim + Cover + Overhead`) while keeping existing catalog-valued rolls undisturbed.

## Tech Stack
- **Frontend:** React, TypeScript, Vite (minimalist high-contrast UI: matte dark shell, crisp white/black rate cards and printable job sheets)
- **Backend / Database:** Supabase (PostgreSQL, Auth, RLS, `SECURITY DEFINER` RPCs)
- **Hosting:** Cloudflare Pages (static Vite production builds)

## Engineering Highlights
- **Atomic RPCs over client-side multi-writes:** Completing a Job Card or removing an accidental `CREATED`-only roll entry executes inside a single PostgreSQL transaction with `FOR UPDATE` row locking—preventing orphaned audit logs or partial state updates.
- **Hybrid Valuation Engine:** Existing stock stays on the Rate Card + adjustment-rule fallback (`+ply`, `+cover mm`, minimum floor), while Job Card-linked rolls lock `actual_rate_per_mm` and propagate it proportionally across length cuts and width splits.
- **Strict Role Boundaries (DB + UI):** Enforced at the PostgreSQL policy layer across `admin`, `manager`, and `staff`—never just hidden buttons in React.
- **Input Guardrails Against Costing Errors:** Server-side recalculation, auto-computed carcass thickness, explicit `TOP` / `BOT` cover rows, mismatch warnings (grade vs. cover rate, rating vs. GSM), and a mandatory monthly overhead input.

## Explore This Case Study
- [System Architecture, RBAC & Edge Cases](docs/architecture.md)
- [Manufacturing Costing Model (Synthetic Worked Example)](docs/costing-model.md)
- [Sanitized PostgreSQL RLS & RPC Patterns](sql/schema-patterns.sql)

## Author
**Evin R Mathews** — 2nd-year BCA (AI), Jain (Deemed-to-be University), Kochi  
[LinkedIn](https://www.linkedin.com/in/evin-r-mathews-70b72538a)
