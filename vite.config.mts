// oxlint-disable new-cap
import { defineConfig, lazyPlugins } from "vite-plus";
import RubyPlugin from "vite-plugin-ruby";
import FullReload from "vite-plugin-full-reload";
import Vue from "@vitejs/plugin-vue";
import tailwindcss from "@tailwindcss/vite";
import svgLoader from "vite-svg-loader";

export default defineConfig({
  fmt: {
    printWidth: 120,
    trailingComma: "none",
    semi: true,
    ignorePatterns: ["app/frontend/api/**/*", ".mise/**/*", "*.json", "*.md", "*.html", "*.yml", "*.yaml"]
  },
  lint: {
    plugins: ["eslint", "node", "promise", "import"],
    categories: {
      correctness: "error",
      style: "error",
      restriction: "warn",
      suspicious: "warn",
      pedantic: "off"
    },
    env: {
      commonjs: true,
      es2024: true
    },
    ignorePatterns: [
      "docs/.vitepress/cache/**",
      "app/frontend/api/**",
      "vitepress/**",
      "reports/**",
      ".mise/**/*",
      "public/**"
    ],
    rules: {
      "sort-keys": "off",
      "sort-imports": "off",
      "arrow-body-style": "off",
      "no-ternary": "off",
      curly: "off",
      "no-magic-numbers": "off",
      "capitalized-comments": "off",
      "promise/prefer-await-to-callbacks": "off",
      "id-length": "off",
      "one-var": "off",
      "func-style": [
        "error",
        "declaration",
        {
          allowArrowFunctions: true
        }
      ],
      "import/group-exports": "off",
      "import/prefer-default-export": "off",
      "import/no-named-export": "off",
      "vite-plus/prefer-vite-plus-imports": "error"
    },
    overrides: [
      {
        files: ["*.ts"],
        plugins: ["typescript"],
        rules: {
          "import/no-named-export": "off",
          "import/prefer-default-export": "off",
          "import/no-namespace": "off",
          "node/no-process-env": "off",
          "node/no-sync": "off",
          "import/no-nodejs-modules": "off",
          "typescript/explicit-module-boundary-types": "off",
          "typescript/explicit-function-return-type": "off",
          "typescript/no-explicit-any": "off",
          "init-declarations": "off",
          "max-statements": "off",
          "no-console": "off"
        }
      },
      {
        files: ["*.vue"],
        plugins: ["vue"],
        rules: {
          "vue/max-props": [
            "warn",
            {
              maxProps: 5
            }
          ]
        }
      }
    ],
    options: {
      // Preserve the existing syntax-only lint policy during the toolchain migration.
      typeAware: false,
      typeCheck: false
    },
    jsPlugins: [
      {
        name: "vite-plus",
        specifier: "vite-plus/oxlint-plugin"
      }
    ]
  },
  plugins: lazyPlugins(() => [
    tailwindcss(),
    Vue(),
    svgLoader(),
    RubyPlugin(),
    FullReload(["app/views/**/*", "config/routes.rb", "app/controllers/**/*"])
  ])
});
