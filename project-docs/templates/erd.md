# ERD: <project name>
Version <n> - <YYYY-MM-DD> - Based on PRD v<n>

<!--
The data model, written with the data-model skill from the approved PRD (prd.md). Table,
column and value names come from the PRD glossary (one English code name per term). Change
the schema here first, then in migrations; a session that needs a schema change outside its
scope asks for it in its handoff.
Postgres stack (default): a physical schema with real types, constraints and RLS.
Stack not Postgres or not decided: a logical ERD with the same sections 1-5, 9 and 11.
Mermaid renders on GitHub: https://mermaid.js.org/syntax/entityRelationshipDiagram.html
-->

## 1. Overview

<!-- 2-3 sentences: the core things the system tracks and the shape of the data. -->

## 2. Diagram

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : "places"
    ORDERS ||--|{ ORDER_ITEMS : "contains"
    PRODUCTS ||--o{ ORDER_ITEMS : "appears in"

    CUSTOMERS {
        uuid id PK
        text name
        text email "PII"
        timestamptz created_at
    }
    ORDERS {
        uuid id PK
        uuid customer_id FK
        text status "draft | placed | cancelled"
        timestamptz created_at
    }
    ORDER_ITEMS {
        uuid id PK
        uuid order_id FK
        uuid product_id FK
        integer quantity
    }
    PRODUCTS {
        uuid id PK
        text name
        numeric price
    }
```

## 3. Tables

<!-- Per table: Purpose (one sentence), Glossary term, Source (US-/BR- IDs), then the columns. -->

### customers

**Purpose:** <...> **Glossary:** <term> **Source:** <US-001>

| Column | Type | Null | Default | Constraints | Notes |
|---|---|---|---|---|---|
| id | uuid | no | gen_random_uuid() | PK | |
| created_at | timestamptz | no | now() | | |
| updated_at | timestamptz | no | now() | | trigger |

## 4. Relationships

<!-- a -> b: cardinality, meaning in one sentence, on delete (cascade / restrict / set null, and why), source. -->

## 5. Derived values

<!-- Each computed status or total: its definition, and whether it is a view, a generated column or a query. -->

## 6. Value sets

<!-- Each status/type list: the allowed values (glossary code values) and how they are enforced. -->

## 7. Access (RLS and roles)

<!-- Per table: who can select / insert / update / delete, and the policy in words. DB roles and their grants. -->

## 8. Indexes

<!-- Only foreign keys used in joins, unique business keys, and query paths the PRD clearly needs. -->

## 9. Coverage map

<!-- Every US- and BR- ID from the PRD with its tables; ⚠️ for a story with no table. -->

| Story / rule | Tables |
|---|---|

## 10. Decisions

<!-- Dated one-line decisions made while modeling. -->

## 11. Open questions
