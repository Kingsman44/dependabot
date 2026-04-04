# frozen_string_literal: true

describe Gitlab::Codeowners::Matcher do
  subject(:owners) { described_class.new(rules, file_paths).resolve }

  let(:rule) { Gitlab::Codeowners::Parser::Rule }
  let(:section_class) { Gitlab::Codeowners::Parser::Section }

  describe "simple rules without sections" do
    let(:rules) do
      [
        rule.new(pattern: "*", owners: ["@default-owner"], section: nil, exclusion: false),
        rule.new(pattern: "*.rb", owners: ["@ruby-team"], section: nil, exclusion: false),
        rule.new(pattern: "README.md", owners: ["@docs-team", "@admin"], section: nil, exclusion: false)
      ]
    end

    context "when file matches a specific pattern" do
      let(:file_paths) { ["app/models/user.rb"] }

      it "returns owners from the last matching rule" do
        expect(owners).to eq(["@ruby-team"])
      end
    end

    context "when file matches only the catch-all" do
      let(:file_paths) { ["Makefile"] }

      it "returns catch-all owners" do
        expect(owners).to eq(["@default-owner"])
      end
    end

    context "when file matches an exact filename pattern" do
      let(:file_paths) { ["README.md"] }

      it "returns owners from the exact match" do
        expect(owners).to eq(["@docs-team", "@admin"])
      end
    end

    context "with multiple files" do
      let(:file_paths) { ["app/models/user.rb", "Makefile", "README.md"] }

      it "returns unique owners from all matched files" do
        expect(owners).to contain_exactly("@ruby-team", "@default-owner", "@docs-team", "@admin")
      end
    end
  end

  describe "last-match-wins within a section" do
    let(:rules) do
      [
        rule.new(pattern: "*.rb", owners: ["@ruby-team"], section: nil, exclusion: false),
        rule.new(pattern: "*.rb", owners: ["@override-team"], section: nil, exclusion: false)
      ]
    end

    let(:file_paths) { ["app.rb"] }

    it "uses owners from the last matching rule" do
      expect(owners).to eq(["@override-team"])
    end
  end

  describe "sectioned rules" do
    let(:backend_section) do
      section_class.new(name: "Backend", optional: false, approvals_required: 0, default_owners: [])
    end
    let(:frontend_section) do
      section_class.new(name: "Frontend", optional: true, approvals_required: 0, default_owners: [])
    end

    let(:rules) do
      [
        rule.new(pattern: "*", owners: ["@default-owner"], section: nil, exclusion: false),
        rule.new(pattern: "/app/", owners: ["@backend-team"], section: backend_section, exclusion: false),
        rule.new(pattern: "*.vue", owners: ["@frontend-team"], section: frontend_section, exclusion: false)
      ]
    end

    context "when file matches rules from multiple sections" do
      let(:file_paths) { ["app/components/header.vue"] }

      it "collects owners from all matching sections" do
        expect(owners).to contain_exactly("@default-owner", "@backend-team", "@frontend-team")
      end
    end

    context "when file matches only the global section" do
      let(:file_paths) { ["Gemfile"] }

      it "returns only global owners" do
        expect(owners).to eq(["@default-owner"])
      end
    end
  end

  describe "exclusion patterns" do
    let(:api_section) do
      section_class.new(name: "API", optional: false, approvals_required: 0, default_owners: [])
    end

    let(:rules) do
      [
        rule.new(pattern: "/app/api/", owners: ["@api-team"], section: api_section, exclusion: false),
        rule.new(pattern: "/app/api/internal/", owners: [], section: api_section, exclusion: true)
      ]
    end

    context "when file is excluded by exclusion pattern" do
      let(:file_paths) { ["app/api/internal/health.rb"] }

      it "does not include owners from the excluded section" do
        expect(owners).to be_empty
      end
    end

    context "when file matches section but is not excluded" do
      let(:file_paths) { ["app/api/users_controller.rb"] }

      it "includes owners from the section" do
        expect(owners).to eq(["@api-team"])
      end
    end
  end

  describe "directory patterns" do
    let(:rules) do
      [
        rule.new(pattern: "/docs/", owners: ["@docs-team"], section: nil, exclusion: false)
      ]
    end

    context "when file is inside the directory" do
      let(:file_paths) { ["docs/guide.md"] }

      it "matches files inside the directory" do
        expect(owners).to eq(["@docs-team"])
      end
    end

    context "when file is deeply nested inside the directory" do
      let(:file_paths) { ["docs/api/v2/reference.md"] }

      it "matches deeply nested files" do
        expect(owners).to eq(["@docs-team"])
      end
    end

    context "when file is outside the directory" do
      let(:file_paths) { ["src/docs_helper.rb"] }

      it "does not match" do
        expect(owners).to be_empty
      end
    end
  end

  describe "globstar patterns" do
    let(:rules) do
      [
        rule.new(pattern: "/app/**/*.rb", owners: ["@ruby-team"], section: nil, exclusion: false)
      ]
    end

    context "when file matches the globstar pattern" do
      let(:file_paths) { ["app/models/user.rb"] }

      it "matches nested ruby files" do
        expect(owners).to eq(["@ruby-team"])
      end
    end

    context "when file is deeply nested" do
      let(:file_paths) { ["app/services/auth/token_service.rb"] }

      it "matches deeply nested files" do
        expect(owners).to eq(["@ruby-team"])
      end
    end

    context "when file does not match the extension" do
      let(:file_paths) { ["app/frontend/component.vue"] }

      it "does not match" do
        expect(owners).to be_empty
      end
    end
  end

  describe "no matching rules" do
    let(:rules) do
      [
        rule.new(pattern: "*.rb", owners: ["@ruby-team"], section: nil, exclusion: false)
      ]
    end

    let(:file_paths) { ["package.json"] }

    it "returns empty array" do
      expect(owners).to be_empty
    end
  end

  describe "section default owners" do
    let(:infra_section) do
      section_class.new(name: "Infra", optional: false, approvals_required: 0, default_owners: ["@infra-default"])
    end

    let(:rules) do
      [
        rule.new(pattern: "/k8s/", owners: [], section: infra_section, exclusion: false)
      ]
    end

    let(:file_paths) { ["k8s/deployment.yml"] }

    it "falls back to section default owners when rule has empty owners" do
      expect(owners).to eq(["@infra-default"])
    end
  end

  describe "deduplication of owners across sections" do
    let(:backend_section) do
      section_class.new(name: "Backend", optional: false, approvals_required: 0, default_owners: [])
    end
    let(:review_section) do
      section_class.new(name: "Review", optional: false, approvals_required: 0, default_owners: [])
    end

    let(:rules) do
      [
        rule.new(pattern: "*", owners: ["@shared-team", "@extra"], section: nil, exclusion: false),
        rule.new(pattern: "*.rb", owners: ["@shared-team", "@backend"], section: backend_section, exclusion: false),
        rule.new(pattern: "*", owners: ["@shared-team", "@reviewer"], section: review_section, exclusion: false)
      ]
    end

    let(:file_paths) { ["app.rb"] }

    it "deduplicates owners across all sections" do
      expect(owners).to contain_exactly("@shared-team", "@extra", "@backend", "@reviewer")
    end
  end

  describe "edge cases" do
    context "with empty file_paths" do
      let(:rules) do
        [rule.new(pattern: "*", owners: ["@default"], section: nil, exclusion: false)]
      end
      let(:file_paths) { [] }

      it "returns empty array" do
        expect(owners).to be_empty
      end
    end

    context "with empty rules" do
      let(:rules) { [] }
      let(:file_paths) { ["README.md"] }

      it "returns empty array" do
        expect(owners).to be_empty
      end
    end

    context "with anchored pattern" do
      let(:rules) do
        [rule.new(pattern: "/config/database.yml", owners: ["@dba-team"], section: nil, exclusion: false)]
      end

      context "when file matches" do
        let(:file_paths) { ["config/database.yml"] }

        it "matches the file at the root" do
          expect(owners).to eq(["@dba-team"])
        end
      end

      context "when file is at a different path" do
        let(:file_paths) { ["nested/config/database.yml"] }

        it "does not match" do
          expect(owners).to be_empty
        end
      end
    end

    context "with basename matching in subdirectories" do
      let(:rules) do
        [rule.new(pattern: "Makefile", owners: ["@build-team"], section: nil, exclusion: false)]
      end
      let(:file_paths) { ["sub/Makefile"] }

      it "matches by basename in subdirectories" do
        expect(owners).to eq(["@build-team"])
      end
    end

    context "with path separator pattern" do
      let(:rules) do
        [rule.new(pattern: "config/database.yml", owners: ["@dba"], section: nil, exclusion: false)]
      end
      let(:file_paths) { ["config/database.yml"] }

      it "matches full path for patterns containing /" do
        expect(owners).to eq(["@dba"])
      end
    end
  end

  describe "complex scenario with multiple sections and exclusions" do
    let(:api_section) do
      section_class.new(name: "API", optional: false, approvals_required: 0, default_owners: [])
    end
    let(:frontend_section) do
      section_class.new(name: "Frontend", optional: true, approvals_required: 0, default_owners: [])
    end

    let(:rules) do
      [
        rule.new(pattern: "*", owners: ["@default"], section: nil, exclusion: false),
        rule.new(pattern: "/app/api/**/*.rb", owners: ["@api-team"], section: api_section, exclusion: false),
        rule.new(pattern: "/app/api/internal/", owners: [], section: api_section, exclusion: true),
        rule.new(pattern: "/app/frontend/**/*.vue", owners: ["@fe-team"], section: frontend_section, exclusion: false),
        rule.new(pattern: "/app/frontend/vendor/", owners: [], section: frontend_section, exclusion: true)
      ]
    end

    context "when file is in API but not excluded" do
      let(:file_paths) { ["app/api/v2/users.rb"] }

      it "returns owners from global and API sections" do
        expect(owners).to contain_exactly("@default", "@api-team")
      end
    end

    context "when file is in excluded API path" do
      let(:file_paths) { ["app/api/internal/health.rb"] }

      it "returns only global owners, API section excluded" do
        expect(owners).to eq(["@default"])
      end
    end

    context "when file is in frontend but not excluded" do
      let(:file_paths) { ["app/frontend/components/button.vue"] }

      it "returns owners from global and frontend sections" do
        expect(owners).to contain_exactly("@default", "@fe-team")
      end
    end

    context "when file is in excluded frontend path" do
      let(:file_paths) { ["app/frontend/vendor/lib.vue"] }

      it "returns only global owners, frontend section excluded" do
        expect(owners).to eq(["@default"])
      end
    end
  end
end
