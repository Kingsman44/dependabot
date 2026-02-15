# Agent Development Guide

## IMPORTANT: Approval Required

**ALL file changes require explicit approval.** Before modifying any file, explain what will change, why, and any risks. Wait for approval before proceeding.

## Build/Lint/Test Commands

- **Run all tests**: `bundle exec rspec` or `rake test`
- **Run single test file**: `bundle exec rspec spec/path/to/file_spec.rb`
- **Run single test**: `bundle exec rspec spec/path/to/file_spec.rb:LINE_NUMBER`
- **Run system tests**: `bundle exec rspec --tag system` or `rake system_test`
- **Ruby lint**: `bundle exec rubocop` (auto-fix: `bundle exec rubocop -a`)
- **JS/TS lint**: `npm run lint`
- **E2E tests**: `npm run e2e:test` (requires app running via `mise run e2e:app`)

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
