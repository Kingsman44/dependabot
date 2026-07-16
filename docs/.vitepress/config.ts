// oxlint-disable node/no-sync import/no-default-export
import { resolve } from "path";
import { copyFileSync } from "fs";

import { defineConfig } from "vitepress";

import { apiDocs } from "./apiDocs";
import { imageDocs } from "./imageDocs";

const ref = process.env.CI_COMMIT_TAG || "main";

export default defineConfig({
  base: process.env.DOCS_URL_BASE || "/dependabot/",
  buildEnd: () => {
    const source = resolve(__dirname, "../../config/schemas/dependabot/configuration.schema.json");
    const target = resolve(__dirname, "../../vitepress/dependabot-gitlab-schema.json");
    copyFileSync(source, target);
  },
  description: "Dependabot dependency updates with GitLab integration",
  ignoreDeadLinks: "localhostLinks",
  outDir: "../vitepress",
  themeConfig: {
    lastUpdated: {},
    // @ts-expect-error custom theme property used in markdown templates
    appRef: ref,
    outline: [2, 4],
    search: {
      provider: "local"
    },
    footer: {
      message:
        'Released under the <a href="https://gitlab.com/dependabot-gitlab/dependabot/-/blob/main/LICENSE">MIT License</a>.',
      copyright:
        "ermission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the 'Software')"
    },
    nav: [
      { text: "Guide", ...imageDocs() },
      {
        text: ref,
        items: [
          { text: "Changelog", link: "https://gitlab.com/dependabot-gitlab/dependabot/-/blob/main/CHANGELOG.md" },
          { text: "Contributing", link: "https://gitlab.com/dependabot-gitlab/dependabot/-/blob/main/CONTRIBUTING.md" },
          { text: "Issues", link: "https://gitlab.com/dependabot-gitlab/dependabot/-/issues" }
        ]
      }
    ],
    editLink: {
      pattern: "https://gitlab.com/dependabot-gitlab/dependabot/-/edit/main/docs/:path",
      text: "Edit this page on GitLab"
    },
    socialLinks: [
      {
        icon: {
          svg: '<svg role="img" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><title>GitLab</title><path d="M23.93,13.344c0,0-1.281-3.944-1.281-3.945l-2.541-7.824c-0.138-0.408-0.504-0.671-0.934-0.671c-0.002,0-0.004,0-0.006,0   c-0.43,0.002-0.794,0.268-0.927,0.676l-2.417,7.442H8.18L5.759,1.581C5.626,1.173,5.262,0.907,4.831,0.905   c-0.002,0-0.004,0-0.006,0c-0.43,0-0.796,0.263-0.936,0.677c0,0-2.535,7.819-2.535,7.819L0.07,13.344   c-0.19,0.586,0.016,1.223,0.514,1.585c0,0,11.095,8.061,11.095,8.061c0.109,0.079,0.249,0.116,0.383,0.1   c0.091-0.011,0.182-0.046,0.258-0.1l11.097-8.061C23.914,14.568,24.12,13.931,23.93,13.344z M21.016,10.113l-7.542,9.663   l3.141-9.663H21.016z M12,20.788l-0.273-0.842l-3.192-9.833h6.936L12,20.788z M7.389,10.113l3.137,9.663l-7.537-9.663H7.389z    M19.176,2.231l2.206,6.793h-4.413L19.176,2.231z M4.825,2.231l2.21,6.793H2.622L4.825,2.231z M1.225,14.049   c-0.115-0.084-0.163-0.232-0.119-0.368l0.968-2.97l1.409,1.806l5.711,7.321L1.225,14.049z M22.776,14.049l-7.968,5.788l2.26-2.896   l4.862-6.23l0.964,2.969C22.938,13.817,22.891,13.965,22.776,14.049z"/></svg>'
        },
        link: "https://gitlab.com/dependabot-gitlab/dependabot"
      }
    ],
    sidebar: [
      {
        text: "Introduction",
        collapsed: false,
        items: [
          { text: "What is dependabot-gitlab?", link: "/guide/index.html" },
          { text: "Getting started", link: "/guide/getting-started.html" },
          { text: "Standalone mode", link: "/guide/standalone-mode.html" },
          { text: "Service mode", link: "/guide/service-mode.html" },
          { text: "UI", link: "/guide/ui.html" },
          { text: "Authentication", link: "/guide/authentication.html" },
          { text: "Migration to v4+", link: "/guide/migration.html" }
        ]
      },
      {
        text: "Configuration",
        collapsed: false,
        items: [
          { text: "Configuration file", link: "/config/configuration.html" },
          { text: "Common configuration", link: "/config/common-configuration.html" },
          { text: "Local configuration", link: "/config/local-configuration.html" },
          { text: "Environment variables", link: "/config/environment.html" },
          { text: "Webhooks", link: "/config/webhooks.html" },
          { text: "Adding projects", link: "/config/adding-projects.html" },
          { text: "Self-signed certificates", link: "/config/custom-certificates.html" }
        ]
      },
      {
        text: "Features",
        collapsed: false,
        items: [
          { text: "Security updates", link: "/features/security-updates.html" },
          { text: "Closing merge requests", link: "/features/superseded.html" },
          { text: "Merge request commands", link: "/features/commands.html" },
          { text: "Automatic merging", link: "/features/auto-merge.html" },
          { text: "Automatic rebasing", link: "/features/auto-rebase.html" },
          { text: "Release notification", link: "/features/release-notification.html" },
          { text: "Metrics", link: "/features/metrics.html" },
          { text: "Credential proxy", link: "/features/credential-proxy.html" },
          { text: "Obsolete MR cleanup", link: "/features/obsolete-mr-cleanup.html" }
        ]
      },
      {
        text: "API",
        collapsed: false,
        items: [
          { text: "Authentication", link: "/api/authentication.html" },
          { text: "Pagination", link: "/api/pagination.html" },
          { text: "API reference", ...apiDocs() }
        ]
      },
      {
        text: "Administration",
        collapsed: false,
        items: [
          { text: "Rake tasks", link: "/administration/rake.html" },
          { text: "Background jobs", link: "/administration/background-jobs.html" }
        ]
      },
      {
        text: "Developer architecture",
        collapsed: false,
        items: [
          { text: "Current updater flow", link: "/diagrams/current-updater-flow.html" },
          { text: "Legacy updater flow", link: "/diagrams/legacy-updater-flow.html" },
          { text: "Upstream updater instrumentation", link: "/diagrams/upstream-updater-instrumentation.html" }
        ]
      }
    ]
  },
  title: "dependabot-gitlab"
});
