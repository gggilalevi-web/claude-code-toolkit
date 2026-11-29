# ERD: <project name>

<!--
The data model. Entity and column names come from the glossary in prd.md (one English code
name per term). Change the schema here first, then in migrations; a session that needs a
schema change outside its scope asks for it in its handoff.
Mermaid renders on GitHub: https://mermaid.js.org/syntax/entityRelationshipDiagram.html
-->

- Last updated: <YYYY-MM-DD>

```mermaid
erDiagram
    CUSTOMER ||--o{ ORDER : places
    ORDER ||--|{ ORDER_ITEM : contains
    PRODUCT ||--o{ ORDER_ITEM : "appears in"

    CUSTOMER {
        uuid id PK
        text name
        text email
        timestamptz created_at
    }
    ORDER {
        uuid id PK
        uuid customer_id FK
        text status "draft | placed | cancelled"
        timestamptz created_at
    }
    ORDER_ITEM {
        uuid id PK
        uuid order_id FK
        uuid product_id FK
        int quantity
    }
    PRODUCT {
        uuid id PK
        text name
        numeric price
    }
```

## Entities

<!-- One line per entity: what one row is, who may read and write it. -->

| Entity | One row is | Read | Write |
| :- | :- | :- | :- |
| `customer` | <...> | <roles> | <roles> |

## Rules

<!-- Constraints the diagram can't show: uniqueness, allowed status changes, soft delete, retention of personal data. -->
