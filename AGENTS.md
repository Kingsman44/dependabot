# Agent Development Guide

## Build/Lint/Test Commands

- **Run all tests**: `bundle exec rspec` or `rake test`
- **Run single test file**: `bundle exec rspec spec/path/to/file_spec.rb`
- **Run single test**: `bundle exec rspec spec/path/to/file_spec.rb:LINE_NUMBER`
- **Run system tests**: `bundle exec rspec --tag system` or `rake system_test`
- **Ruby lint**: `bundle exec rubocop` (auto-fix: `bundle exec rubocop -a`)
- **JS/TS lint**: `bun run lint`
- **E2E tests**: `bun e2e:test` (requires app running via `mise run e2e:app`)

## Code Style Guidelines

- **Ruby**: Double quotes for strings, frozen string literals (`# frozen_string_literal: true`), max line length 120
- **Methods**: Max 15 lines, use keyword arguments for multiple params, document with YARD comments
- **Naming**: snake_case for files/methods, CamelCase for classes, follow Rails conventions
- **Imports**: Alphabetical order, group by type (stdlib, gems, local), no unused imports
- **Types**: Use strong typing where beneficial, YARD docs for method signatures
- **Error handling**: Explicit rescue blocks, avoid silent failures, use specific exception classes
- **Testing**: Use RSpec with factory_bot, max 15 lines per test, max 4 expectations, integration tag for DB tests
- **JS/TS**: Semicolons, no trailing commas, 120 char line length, prefer const/let, Shopify ESLint config
- **Comments**: Avoid describing obvious behavior of code that code itself makes clear

## Change Management Workflow

When making changes to the codebase, always follow this workflow:

### 1. Explain Before Implementing

- **Never apply changes immediately** without first explaining what will be changed and why
- Provide a clear description of:
  - What files/code will be modified
  - What specific changes will be made
  - Why these changes are necessary
  - What the expected outcome is
  - Any potential risks or side effects

### 2. Justify Your Approach

- When debugging or operating on assumptions, always:
  - State your assumptions explicitly
  - Explain the reasoning behind your proposed solution
  - Discuss alternative approaches considered (if applicable)
  - Highlight any uncertainties or areas where you need clarification

### 3. Wait for Approval

- After explaining the proposed changes, **wait for explicit approval** before:
  - Modifying any files
  - Running destructive commands
  - Making configuration changes
  - Committing code

### 4. Example Workflow

**Good:**

```
I found that the User model is missing validation for email uniqueness.
I propose adding `validates :email, uniqueness: true` to app/models/user.rb:15.
This will prevent duplicate email addresses in the database.

Risk: Existing duplicate emails in the database will cause validation errors.
Should I proceed?
```

**Bad:**

```
Fixed the email validation issue.
[Already made changes without explanation or approval]
```

### 5. Exceptions

- Simple, non-controversial changes like fixing obvious typos may not require approval
- Always use judgment and err on the side of over-communication
