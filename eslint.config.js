import shopifyEslintPlugin from "@shopify/eslint-plugin";
import { defineConfig, globalIgnores } from "eslint/config";

const commonRules = {
  "no-warning-comments": "off",
  "import/no-unresolved": "off",
  "import/no-anonymous-default-export": [
    "error",
    {
      allowAnonymousClass: true,
      allowAnonymousFunction: true,
      allowNew: true,
      allowLiteral: true
    }
  ]
};

export default defineConfig([
  globalIgnores([
    "public/**",
    "vitepress/**",
    "docs/.vitepress/cache/**",
    "reports/**",
    // ingnore generated files
    "app/frontend/api/**"
  ]),
  {
    extends: [shopifyEslintPlugin.configs.esnext],
    files: ["app/frontend/**/*.js", "eslint.config.js", "allure.mjs"],
    rules: {
      "no-console": ["error", { allow: ["warn", "error"] }],
      ...commonRules
    }
  },
  {
    extends: [shopifyEslintPlugin.configs.node, shopifyEslintPlugin.configs.typescript],
    files: ["**/*.ts", "**/*.tsx"],
    rules: {
      "no-console": "off",
      "no-process-env": "off",
      "no-return-await": "off",
      "import/no-extraneous-dependencies": "off",
      ...commonRules
    }
  },
  {
    extends: [shopifyEslintPlugin.configs.prettier],
    rules: {
      "prettier/prettier": [
        "error",
        {
          semi: true,
          trailingComma: "none",
          printWidth: 120
        }
      ]
    }
  }
]);
