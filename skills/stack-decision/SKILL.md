---
name: stack-decision
description: Use when choosing or confirming the tech stack, hosting or major libraries for a project, including versions and deployment.
---

# Stack decision

Recommend the stack that fits the product, the users, the maintainer (often one person), the timeline, the hosting model and the cost of operating it. Not the most popular stack, and not the most interesting one. Output in English to `docs/stack.md` (the project-docs template); discussion with the owner in their language.

Order in a new project (rule 3 of the parallel-sessions skill): the stack first, then the PRD (project-prd skill) and the data model (data-model skill). When the stack is neither the owner's default nor decided yet, the order is PRD, logical data model, this decision, physical schema. Sessions follow `docs/stack.md`; a session that thinks a decision is wrong says so in its handoff and does not work around it.

## 1. The owner's default stack - confirm first
Most projects of one owner fit one stack. Ask the owner once what their default is and record it in `docs/stack.md`; from then on start by checking fit, not by running the full engine. A static page needs no more than plain HTML, CSS and JavaScript on static hosting: say so and stop.

An example default (the author's, for web systems with data): Next.js with TypeScript on managed hosting, managed Postgres with auth and file storage, an automation tool connecting to Postgres through a restricted role, payments through the gateway's hosted page or tokens only. Why a default like this works: managed services move operations to third parties, there is one language end to end, and the maintainer knows it well.

**Fit check** (if every answer is "no", confirm the default, note any assumptions, check versions, and stop):
1. Is it a native mobile app, or does it need deep device access?
2. Is real-time (live updates for many concurrent users) core to the product?
3. Is heavy AI/data processing, scraping, OCR or CPU-bound work core?
4. Is there a hosting, platform or data-residency constraint?
5. Are long-running processes or background jobs beyond what the default's job mechanism handles?
6. Does who pays for and operates the hosting differ from what the default assumes?

If any answer is yes, run the engine (section 3) for the affected part only. Keep the default for everything else.

## 2. Alternative hosting path: a self-managed server
Use only when explicitly chosen or when the fit check shows managed hosting can't serve the need.
- **Cost of this path:** the maintainer owns operations (updates, backups, monitoring, incidents). Say so to the owner explicitly, and with a client, price it in.
- **Hardening is mandatory:** SSH key-only, firewall with only needed ports, container ports blocked from outside (Docker bypasses ufw; use DOCKER-USER rules) and verified by an external port probe, unattended security updates, fail2ban, off-server backups with a tested restore, least-privilege users (no passwordless sudo for the user an AI agent runs as).
- Note any choice that ties a client to the maintainer's infrastructure; prefer accounts in the client's name.

## 3. The engine (when the default doesn't fit)

### 3.1 Classify, then collect inputs
Classify the project first: website, internal tool / CRUD app, CRM, SaaS, marketplace, community, real-time app, automation/integration system, AI/data system, mobile app, high-performance service. Then fill only the missing inputs:
- Users: anonymous, registered, paying, admins, roles, organizations.
- Frontend: SEO, SSR, complex forms, file uploads, admin UI, real-time updates, mobile-first.
- Backend: business logic depth, background jobs, webhooks, integrations, payments, roles, audit logs.
- Data/AI: LLM calls, embeddings/RAG, file parsing, pipelines, reports.
- Scale: users now and in 12 months, concurrency, data volume, latency sensitivity. Don't over-engineer without a confirmed need.
- Maintenance: who maintains it, alone or not, and what they know well. Can they debug it at night?
- Security and privacy: what personal data is held.
If the owner wants a fast answer, give a provisional recommendation and label it provisional.

### 3.2 Families - when to prioritize
| Family | Prioritize when | Avoid when |
|---|---|---|
| TypeScript / Node / Next.js | web-first, integrations, webhooks, one language, SEO + logged-in app | CPU-heavy or data-science core; pure backend API (Next.js) |
| Python (FastAPI / Django) | AI, data processing, OCR, scraping, analytics; FastAPI for a separate AI/data service | the main product is UI-heavy and the team prefers TS |
| PHP (Laravel / WordPress) | client already on PHP/WordPress; content-led sites with non-technical editors (WordPress) | custom SaaS logic or complex permissions (WordPress) |
| Go | high-concurrency services, workers, gateways, predictable resources | simple CRUD apps |
| Java / Kotlin (Spring) | enterprise client already on JVM; Android (Kotlin) | small MVPs, solo maintenance |
| Ruby (Rails), .NET, Rust | only with a strong client/team reason | one person maintaining it alone without that reason |
| Mobile | React Native when sharing React/TS knowledge; Flutter for pixel-consistent UI; native only for deep OS needs | a responsive web app (PWA) would do |

### 3.3 Data stores
- **Postgres** by default for anything relational (almost everything).
- **Redis** only for real queues, caching, rate limiting or pub/sub needs.
- **pgvector** before any dedicated vector DB, and only when embeddings are a confirmed requirement.
- **Document DBs** only for genuinely schema-less data; never as the default for relational data.
- **Analytics/time-series** (ClickHouse, TimescaleDB) only at confirmed high event volume.

### 3.4 AI integration pattern
AI means calling external LLM APIs. Heavy calls run in background jobs, not in request handlers; store prompts/responses/metadata for audit (without unnecessary personal data); no orchestration framework or vector DB before the workflow proves it needs one.

### 3.5 Conflict order
When criteria conflict: 1. security and privacy (personal data is never "internal = lighter"), 2. the maintainer can maintain it, 3. product fit, 4. delivery speed, 5. performance (only with a confirmed scale need). If it can't be resolved cleanly, present two options with explicit trade-offs.

### 3.6 Scoring
Score the 2-3 realistic candidates High/Medium/Low on the criteria that matter for this project: development speed, the maintainer's familiarity, security posture, ecosystem maturity, deployment and operations burden, long-term maintainability, cost (including the maintainer's operations hours), plus real-time / AI / SEO suitability when relevant.

## 4. Security baseline (any stack)
A system holding personal data gets the full security treatment regardless of being "internal". On top: HTTPS everywhere, robust auth (rate limiting, MFA available for admins, session expiry), input validation and output encoding, dependency vulnerability scanning, OWASP Top 10 as the checklist. Internal-only quick wins (IP allowlists, VPN, Basic Auth gate) are added layers, never a replacement.

## 5. Versions - check before finalizing
Never rely on remembered versions. Search the official sources at decision time:
- Prefer LTS and stable majors supported by the hosting platform and key dependencies; avoid EOL, experimental, and brand-new majors without a reason.
- Check: runtime (Node LTS), framework (and its required Node/React versions), the Postgres version on the chosen host, ORM/client library compatibility, package manager, security support window.
- Sources: endoflife.date; nodejs.org previous-releases page; GitHub releases of the framework; the database host's changelog; GitHub Advisory Database and osv.dev for vulnerabilities. For a self-managed server also: the OS release cycle and Docker Engine release notes.
- Give each version a confidence: High (official source checked now), Medium (registry checked, compatibility not deeply checked), Low (stale or partial).

## 6. Output - docs/stack.md
```markdown
# Stack: <Project>
<date> - Default stack confirmed | Default with exceptions | Custom

## 1. Summary
## 2. Assumptions (and any provisional points)
## 3. Stack
Frontend / backend / database / auth / file storage / background jobs / automations / hosting and deployment / environments (local, preview, production; variable names only, never values) / backups / monitoring / external services
## 4. Why
One line per choice.
## 5. Alternatives considered (only when the default wasn't fully kept)
Decision matrix, High/Medium/Low, only relevant criteria.
## 6. Risks
Complexity, cost, operations responsibility, lock-in, dependency risk.
## 7. Versions
Version, source, confidence, what to recheck before implementation.
## 8. Final decision
One clear recommendation.
## 9. Changes
| Date | Area | Decision | Why | Replaces |
A change after the decision is a new dated row naming what it replaces; the sections above are updated to match, and the old row stays.
```

## 7. Anti-patterns
- Microservices, Kubernetes or event-driven architecture before a confirmed need.
- Choosing a technology because it's trendy or worth learning (resume-driven).
- A self-managed server by default (it moves operations onto the maintainer).
- A second language/runtime without a concrete reason; Python just because AI is on the roadmap.
- Next.js as a pure backend; WordPress for deep custom logic; Go for simple CRUD.
- Redis/queues, vector DBs or AI frameworks before the need is confirmed.
- Treating an "internal" system with personal data as low-security.