# MongoDB to PostgreSQL Data Migration

This document describes the process of migrating data from MongoDB to PostgreSQL when upgrading to v4.

## Overview

**IMPORTANT**: This migration must be performed when upgrading from pre-v4 versions (using MongoDB) to v4+ versions (using PostgreSQL).

The migration is split into two phases:

1. **Export Phase** - Run **BEFORE** upgrading to v4 to export MongoDB data to JSON files
2. **Import Phase** - Run **AFTER** deploying v4 to import JSON data into PostgreSQL

::: warning
In order to update from application version v3 to v7, you must first migrate to v4, v5 or v6 and then upgrade to v7 due to migration tool code being removed in v7.
:::

## Models Migrated

✅ **User** - User accounts (passwords will need to be reset)  
✅ **Project** - GitLab projects (project scoped gitlab_access_tokens will need to re-added)  
✅ **Configuration** - Project configurations
✅ **MergeRequest** - Dependency update merge requests  
✅ **Update::Job** - Scheduled update jobs  
✅ **Update::Run** - Job execution records  
✅ **Update::Failure** - Error records

❌ **Skipped**: Session, Update::LogEntry

## Upgrade Process

### Step 1: App version

Ensure you are running last pre-v4 release `v3.76.0-alpha.1` before starting migration.

For kubernetes deployments, update chart version to `3.16.0` and set app version to `v3.76.0-alpha.1`.

### Step 2: Export Data (Before Upgrading)

Run this export task while still on a pre-v4 version with MongoDB:

```bash
# Export MongoDB data to JSON files in to tmp/migration_data/ folder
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

**Important**: Back up these files to a safe location before upgrading!

```bash
# Example: Copy to backup location
cp -r tmp/migration_data /path/to/backup/migration_data_$(date +%Y%m%d)
```

### Step 3: Upgrade to v4

Deploy the v4 version of the application with PostgreSQL configured:

1. Update your deployment to use the v4 version

### Step 4: Import Data (After Upgrading)

Once v4 is deployed and running using Postgresql database, import the data:

```bash
# Copy your backed-up migration data to the v4 deployment
# (location depends on your deployment method)

# Import data from JSON files
bundle exec rake migration:json_to_postgres[path_to_migration_files]

# If running with some data already present in the database, pass option to clear existing data
bundle exec rake migration:json_to_postgres[path_to_migration_files,true]
```

Migration will check if SETTINGS__GITHUB_ACCESS_TOKEN is set. If it is present, a copy of GitHub Advisory Database will be created first and migration will attempt to import vulnerability issue data.

### Step 5: Post-Migration Configuration

After successful migration:

1. **Reset User Passwords** - All users need new passwords set manually:

   ```bash
   # Use the provided rake task to reset passwords
   bundle exec rake dependabot:create_user[username,password]

   # Example:
   bundle exec rake dependabot:create_user[admin,NewSecurePassword123!]
   ```

   **Note**: There is currently no UI workflow to change passwords, so all password management must be done via the rake task.

2. **Re-configure Project Access Tokens** - Update `gitlab_access_token` for each project:

   From UI, use `New Project` button with existing project name and new gitlab access token value. This will add project scoped access token to existing project.

## Troubleshooting

### "Missing required JSON files"

Ensure Phase 1 export completed successfully. Check that all JSON files exist in the input directory.

### "Project not found" errors during MR import

The referenced project wasn't exported. This usually means the MergeRequest references a deleted project. These records will be skipped.

### "Job not found" errors during Run import

The referenced job wasn't exported. This usually means orphaned run data. These records will be skipped.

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

If you need to rollback after importing:

1. Clear PostgreSQL data:

```bash
bundle exec rake migration:json_to_postgres[path_to_migration_files,true]
```

2. Or use database tools:

```bash
bundle exec rails db:reset
```

3. You can re-run the import as many times as needed - the JSON files are not modified

## Environment Variables

List of environment variables to set if running rake tasks locally and not within deployed application container.

### Export (mongo_to_json)

- `SETTINGS__GITLAB_ACCESS_TOKEN` - GitLab access token checked at rails app boot time (not used by migration task, but required for app to boot in production mode)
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

## Security Considerations

- Back up your JSON files securely - they contain sensitive project data
- Delete JSON files after successful migration
- Ensure only authorized personnel have access to the migration files
- All user passwords must be reset using the `dependabot:reset_user_password` rake task
- Re-enter access tokens rather than trying to decrypt/migrate them
