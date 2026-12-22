# Finora CostPro – Hitech Deployment Package

## Goal
## For Hitech

This repository folder is the source-controlled deployment package for installing Finora CostPro into a client Oracle schema and importing the APEX application.

**A Git clone does not itself install the application.** The database installation is run with SQLcl/SQL*Plus using `install_costpro.sql`; the APEX export is imported separately in the target APEX workspace.

## Package structure

```text
Hitech_Deployment/
├── 01_Tables/
│   └── Table_script.sql
├── 02_Functions/
│   ├── f_get_entity_default.sql
│   ├── f_get_user_permissions.sql
│   ├── f_get_value_formula.sql
│   └── fm_get_next_id.sql
├── 03_Procedures/
│   ├── p_cost_calc_prep_new.sql
│   ├── p_cost_calculate_new.sql
│   ├── p_generate_final_cost.sql
│   ├── p_rm_price_copy.sql
│   ├── p_validate_param_formula.sql
│   └── p_validate_product_bom.sql
├── 04_Packages/
│   ├── peacock_authenticate_user.sql
│   └── peacock_authenticate_user.plb
├── 05_Views/
│   └── vw_formula_tree.sql
├── 06_Geometry_Data/
│   └── india_state_geometry.xml
├── 07_Setup_Data/
│   └── FinoraSetup.sql
├── 08_APEX_Application/
│   └── [approved APEX application export]
├── 09_Validation/
│   └── verify_installation.sql
├── install_costpro.sql
└── README.md
```

The repository starter package currently includes the actual `Table_script.sql` and `FinoraSetup.sql` files supplied for this task. Copy the remaining function, procedure, package, view, XML and APEX export files into their named folders before running the installer. Do not create empty placeholder SQL files just to make the installer pass.

## What was found in the supplied table script

The supplied `Table_script.sql` is more than a table-only script: it contains table DDL, two triggers, and foreign-key constraints. It defines 51 tables in total, including `FM_STATE_MAP`, the CostPro costing tables, product/formula/price masters, and Peacock security/navigation tables.

`FM_STATE_MAP` stores the state geometry in a `CLOB` column. The XML file is therefore a separate data-loading asset; it is not automatically loaded merely because the table is created.

The script also includes `HTMLDB_PLAN_TABLE`. Confirm whether this is actually required by CostPro. If it is only a developer/query-plan helper table, consider excluding it from the client application deployment after checking application dependencies.

## Before committing to GitHub

### 1. Review client-specific setup values

The supplied `FinoraSetup.sql` hard-codes, among other things:

- Entity code `COST` and entity name `Finora CostPro`.
- APEX application ID `111` in navigation rows.
- Initial administrator username `ADMIN`.
- Administrator name, email and mobile number.
- A password hash generated from a hard-coded initial password.
- Created-by value `PEACOCK`.

Replace client-specific personal details and credentials. Do not commit production passwords, password hashes, private keys, wallets, connection strings, or client data. Use a client-approved administrator onboarding process and require a password change at first login.

Confirm that the target APEX application ID matches the ID stored in the navigation setup data. If the imported APEX application ID differs, update the setup data before installation.

### 2. Confirm the target schema

Connect as the schema that will own the CostPro objects. Confirm the correct database, PDB/service, schema, tablespace quota, and required privileges. Run the installation first in a fresh DEV/UAT schema.

### 3. Check setup script repeatability

The current setup script performs direct inserts. It is intended for a fresh setup and must not be run repeatedly against an already initialized schema. It also explicitly supplies values for identity/ID columns in some places. Confirm those values do not conflict with existing rows.

## Fresh installation procedure

### Step 1 – Clone the repository

From a terminal:

```bash
git clone <YOUR_REPOSITORY_URL>
cd <YOUR_REPOSITORY_FOLDER>
cd Hitech_Deployment
```

If `Hitech_Deployment` is the repository root, omit the second `cd Hitech_Deployment`.

### Step 2 – Confirm all deployment files are present

Check that every script referenced by `install_costpro.sql` exists. The XML file must be present under `06_Geometry_Data/`, and the approved APEX export must be present under `08_APEX_Application/`.

### Step 3 – Connect using SQLcl

Example:

```bash
sql COSTPRO_DEV@//<DB_HOST>:1521/<SERVICE_NAME>
```

Enter the password when prompted. Use the actual client schema and connection details supplied by the DBA. Do not put passwords in shell history or commit connection files containing secrets.

### Step 4 – Run the database installer

From the `Hitech_Deployment` directory, in the SQLcl session:

```sql
@install_costpro.sql
```

The installer enables SQL error exit and creates `costpro_installation.log`. It pauses at the geometry stage because the exact XML loading mechanism has not yet been supplied/verified. Load the XML using the approved loader, confirm the state rows in `FM_STATE_MAP`, then press Enter to continue.

**Do not run this installer against a populated schema.** Oracle DDL issues implicit commits, so a single rollback cannot undo a partially completed installation.

### Step 5 – Review installation log and validation

Review `costpro_installation.log`. Resolve every SQL error. Run:

```sql
@09_Validation/verify_installation.sql
```

Confirm there are no unexpected invalid objects or compilation errors, and that the entity, administrator, state geometry, currencies, states, districts, UOMs and elements are present.

### Step 6 – Import APEX application

Database installation and APEX application import are separate activities:

1. Sign in to the target APEX workspace.
2. Import the approved CostPro application export from `08_APEX_Application/`.
3. Confirm the parsing schema is the schema where the database objects were installed.
4. Confirm the application ID and navigation menu IDs/page IDs.
5. Configure authentication, authorization, application settings, credentials, REST services, static files and other environment-specific components.
6. Run the application and complete the smoke tests below.

## Deployment order

The installer currently uses this sequence:

1. Tables, triggers and foreign-key constraints.
2. Functions.
3. Procedures.
4. Authentication package specification and body.
5. View.
6. State geometry data load (manual pause pending the approved XML loader).
7. Initial setup data.
8. Database validation.
9. APEX application import (manual APEX Builder step).

**Dependency review is still required.** The exact SQL file contents for the functions, procedures, package and view must be reviewed together before the order is approved for production. If an object depends on another object, adjust the order accordingly. The package `.sql` is assumed to be its specification and `.plb` its body; verify this from the files.

## Post-install smoke test

- [ ] No unexpected invalid database objects.
- [ ] No unresolved compilation errors.
- [ ] `FM_STATE_MAP` contains the expected geometry rows.
- [ ] Entity `COST` is active.
- [ ] Initial administrator is active, unlocked and able to log in.
- [ ] Administrator can access the intended navigation menus.
- [ ] Currency, state, district, UOM and element masters are populated.
- [ ] Product, category, group and overhead configuration pages open.
- [ ] Raw Material Price entry and retrieval work.
- [ ] Cost BOM and formula configuration work.
- [ ] Cost Preparation and cost calculation complete using approved test data.
- [ ] Final Cost generation and reports are validated.
- [ ] Application logs and database errors are reviewed.

## Upgrade and future releases

Do not use the fresh-install script to upgrade an existing client installation. For each later release:

- Create a release folder or tag, for example `releases/v1.0.0`.
- Maintain separate, ordered migration scripts (for example `upgrade/v1.0.1/`) containing only the changes for that release.
- Record the required starting version and target version.
- Back up the database before applying the migration.
- Test the migration against a copy of the client's current schema.
- Never modify a previously released script; add a new migration.

## Git workflow

From the repository root:

```bash
git status
git add Hitech_Deployment/
git diff --cached
git commit -m "Add Finora CostPro Hitech deployment package"
git push
```

Before pushing, inspect the staged diff for passwords, password hashes, personal contact details, client data, connection details, wallets, keys and other secrets.

## Deployment record

| Field | Value |
|---|---|
| Product | Finora CostPro |
| Client | Hitech |
| Release | To be assigned |
| Target environment | DEV / UAT / PROD |
| Database version / service | To be completed |
| Schema owner | To be completed |
| APEX workspace | To be completed |
| APEX application ID | Confirm against export and setup data |
| Deployment date / executor | To be completed |
| Result / log location | To be completed |

## Items still required to make this a one-command deployment

1. The remaining function, procedure, package and view SQL files.
2. The India state geometry XML and the exact approved loading method (SQL/PLSQL/SQLcl/other).
3. The APEX application export and any supporting static files or plug-ins.
4. Confirmation that the APEX application ID is `111` in the target import.
5. A reviewed, client-safe setup script and confirmed clean-schema installation test.

Until those items are supplied and tested together, treat `install_costpro.sql` as a deployment driver template, not as a production-certified installer.
# Finora-CostPro-Deployment
