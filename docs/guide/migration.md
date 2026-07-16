# MongoDB to PostgreSQL data migration

This guide explains how to migrate data from MongoDB to PostgreSQL when upgrading to version 4.

## Overview

**Important:** You must complete this migration when upgrading from a pre-v4 release that uses MongoDB to version 4 or
later, which uses PostgreSQL.

The migration has two phases:

1. **Export phase:** Before upgrading, export the MongoDB data to JSON files.
2. **Import phase:** After deploying version 4, import the JSON data into PostgreSQL.

::: warning
To upgrade directly from version 3 to version 7, first migrate to version 4, 5, or 6. The migration tooling was removed
in version 7.
:::

## Migrated models

- ✅ `User` — user accounts; passwords must be reset
- ✅ `Project` — GitLab projects; project-scoped `gitlab_access_token` values must be re-added
- ✅ `Configuration` — project configurations
- ✅ `MergeRequest` — dependency update merge requests
- ✅ `Update::Job` — scheduled update jobs
- ✅ `Update::Run` — job execution records
- ✅ `Update::Failure` — error records
- ❌ `Session` and `Update::LogEntry` — not migrated

## Upgrade process

### Step 1: App version

Before starting the migration, ensure that you are running the final pre-v4 release, `v3.76.0-alpha.1`.

For Kubernetes deployments, update the chart to version `3.16.0` and the application to version `v3.76.0-alpha.1`.

### Step 2: Export data before upgrading

Run this export task while still on a pre-v4 version with MongoDB:

```bash
# Export MongoDB data to JSON files in the tmp/migration_data/ directory
bundle exec rake migration:mongo_to_json

# Or specify custom output directory
bundle exec rake migration:mongo_to_json[path_to_migration_files]
```

This will create JSON files in `tmp/migration_data/`:

- `user.json`
- `project.json`
- `merge_request.json`
- `update_job.json`
- `update_run.json`
- `update_failure.json`
- `vulnerability_issue.json`

**Important:** Back up these files to a secure location before upgrading.

```bash
# Example: Copy to backup location
cp -r tmp/migration_data /path/to/backup/migration_data_$(date +%Y%m%d)
```

### Step 3: Upgrade to version 4

Configure PostgreSQL and update your deployment to application version 4.

### Step 4: Import data after upgrading

After version 4 is running with a PostgreSQL database, import the data:

```bash
# Copy your backed-up migration data to the v4 deployment
# (location depends on your deployment method)

# Import data from JSON files
bundle exec rake migration:json_to_postgres[path_to_migration_files]

# If running with some data already present in the database, pass option to clear existing data
bundle exec rake migration:json_to_postgres[path_to_migration_files,true]
```

The migration checks whether `SETTINGS__GITHUB_ACCESS_TOKEN` is set. When it is present, the migration first creates a
copy of the GitHub Advisory Database and then attempts to import vulnerability issue data.

### Step 5: Complete post-migration configuration

After the migration succeeds:

1. **Reset user passwords.** Set a new password for every user:

   ```bash
   # Use the provided rake task to reset passwords
   bundle exec rake dependabot:create_user[username,password]

   # Example:
   bundle exec rake dependabot:create_user[admin,NewSecurePassword123!]
   ```

   **Note:** The UI does not currently provide a password-change workflow. Use the Rake task for all password changes.

2. **Reconfigure project access tokens.** Update `gitlab_access_token` for every project:

   In the UI, select **New project** and enter the existing project name and a new GitLab access token. This adds the
   project-scoped token to the existing project.

## Troubleshooting

### "Missing required JSON files"

Ensure Phase 1 export completed successfully. Check that all JSON files exist in the input directory.

### "Project not found" errors during MR import

The referenced project was not exported. This usually means that the `MergeRequest` references a deleted project. The
import skips these records.

### "Job not found" errors during Run import

The referenced job was not exported. This usually indicates orphaned run data. The import skips these records.

### Import fails partway through

If import fails, you can clear data and retry:

```bash
bundle exec rake migration:json_to_postgres[path_to_migration_files,true]
```

### Some records are skipped

This is normal. Common reasons:

- Orphaned Update::Failure records referencing non-existent runs
- MergeRequests referencing deleted projects
- Data inconsistencies from the MongoDB database

Check the error report at the end of the import for details.

## Rollback

To roll back after importing, choose one of these options:

1. Clear the PostgreSQL data and rerun the import:

   ```bash
   bundle exec rake migration:json_to_postgres[path_to_migration_files,true]
   ```

2. Reset the database with Rails:

   ```bash
   bundle exec rails db:reset
   ```

You can rerun the import as many times as necessary because it does not modify the JSON files.

## Environment variables

Set the following environment variables when running the Rake tasks locally instead of in the deployed application
container.

### Export (mongo_to_json)

- `SETTINGS__GITLAB_ACCESS_TOKEN` - GitLab access token checked when Rails starts; the migration does not use it, but the
  production application requires it
- `SECRET_KEY_BASE` - encryption key used for production environment (should match production deployment)
- `RAILS_ENV` - should be set to `production`, otherwise development configuration is used
- `MONGODB_DATABASE` - MongoDB database name (default: dependabot_gitlab_production)
- `MONGODB_URL` - set to MongoDB connection string (default: `mongodb://localhost:27017`)
- `MONGODB_USER` - MongoDB username (if authentication is used)
- `MONGODB_PASSWORD` - MongoDB password (if authentication is used)

### Import (json_to_postgres)

- `SECRET_KEY_BASE` - encryption key used for production environment (should match production deployment)
- `RAILS_ENV` - should be set to `production`, otherwise development configuration is used
- `DB_NAME` - PostgreSQL database name (default: dependabot_gitlab_${RAILS_ENV})
- `DB_USERNAME` - PostgreSQL username (if authentication is used), required for RAILS_ENV=production
- `DB_PASSWORD` - PostgreSQL password (if authentication is used), required for RAILS_ENV=production
- `DB_HOST` - PostgreSQL host, required for RAILS_ENV=production
- `DB_PORT` - PostgreSQL port (default: 5432)
- `SETTINGS__GITHUB_ACCESS_TOKEN` - GitHub access token to import vulnerability issues (optional)

## Security considerations

- Store the JSON backups securely because they contain sensitive project data.
- Delete the JSON files after a successful migration.
- Restrict access to the migration files to authorized personnel.
- Reset every user password with the `dependabot:create_user` Rake task.
- Re-enter access tokens instead of trying to decrypt or migrate them.
