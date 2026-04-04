# frozen_string_literal: true

describe Gitlab::Codeowners::Parser do
  subject(:rules) { described_class.new(content).parse }

  let(:fixture_path) { Rails.root.join("spec/fixture/codeowners") }

  describe "simple rules without sections" do
    let(:content) { File.read(fixture_path.join("simple.txt")) }

    it "skips comments and blank lines", :aggregate_failures do
      expect(rules.size).to eq(4)
      expect(rules.map(&:pattern)).to eq(["*", "*.rb", "/docs/", "README.md"])
    end

    it "parses catch-all rule" do
      expect(rules.first).to have_attributes(pattern: "*", owners: ["@default-owner"], section: nil, exclusion: false)
    end

    it "parses multiple owners" do
      readme_rule = rules.find { |r| r.pattern == "README.md" }
      expect(readme_rule.owners).to eq(["@docs-team", "@admin"])
    end

    it "sets no section for global rules" do
      expect(rules).to all(have_attributes(section: nil))
    end
  end

  describe "sectioned rules" do
    let(:content) { File.read(fixture_path.join("sectioned.txt")) }

    it "parses global rules before sections" do
      global_rule = rules.first
      expect(global_rule).to have_attributes(pattern: "*", owners: ["@default-owner"], section: nil)
    end

    it "assigns section to rules", :aggregate_failures do
      backend_rules = rules.select { |r| r.section&.name == "Backend" }
      expect(backend_rules.size).to eq(2)
      expect(backend_rules.map(&:pattern)).to eq(["/app/", "/lib/"])
    end

    it "parses required section rules" do
      app_rule = rules.find { |r| r.pattern == "/app/" }
      expect(app_rule.section.name).to eq("Backend")
      expect(app_rule.owners).to eq(["@backend-team"])
    end

    it "parses optional section" do
      vue_rule = rules.find { |r| r.pattern == "*.vue" }
      expect(vue_rule.section).to have_attributes(name: "Frontend", optional: true)
    end

    it "parses section with approvals required" do
      creds_rule = rules.find { |r| r.pattern == "/config/credentials/" }
      expect(creds_rule.section).to have_attributes(name: "Security", approvals_required: 2)
    end

    it "applies default owners from section header when rule has no explicit owners" do
      docker_rule = rules.find { |r| r.pattern == "/docker/" }
      expect(docker_rule.owners).to eq(["@devops-team"])
    end

    it "applies section default owners to rules without owners" do
      docs_rule = rules.find { |r| r.pattern == "/docs/" }
      expect(docs_rule.owners).to eq(["@docs-lead"])
    end
  end

  describe "complex patterns" do
    let(:content) { File.read(fixture_path.join("complex.txt")) }

    it "parses globstar patterns", :aggregate_failures do
      globstar_rules = rules.select { |r| r.pattern&.include?("**") }
      expect(globstar_rules.size).to eq(4)
      expect(globstar_rules.map(&:pattern)).to include("/app/api/**/*.rb", "/k8s/**/*")
    end

    it "parses group/subgroup owners" do
      api_rule = rules.find { |r| r.pattern == "/app/api/**/*.rb" }
      expect(api_rule.owners).to include("@backend/core")
    end

    it "parses role-based owners" do
      api_v2_rule = rules.find { |r| r.pattern == "/app/api/v2/" }
      expect(api_v2_rule.owners).to include("@@maintainer")
    end

    it "parses exclusion patterns", :aggregate_failures do
      exclusions = rules.select(&:exclusion?)
      expect(exclusions.size).to eq(3)
      expect(exclusions.map(&:pattern)).to include("/app/api/internal/", "/app/frontend/vendor/")
    end

    it "marks exclusion rules correctly" do
      internal_rule = rules.find { |r| r.pattern == "/app/api/internal/" }
      expect(internal_rule).to have_attributes(exclusion: true)
      expect(internal_rule.section.name).to eq("API")
    end
  end

  describe "section parsing" do
    context "with required section" do
      let(:content) { "[Backend]\n/app/ @team" }

      it "parses as non-optional with zero approvals" do
        expect(rules.first.section).to have_attributes(name: "Backend", optional: false, approvals_required: 0)
      end
    end

    context "with optional section" do
      let(:content) { "^[Optional]\n/app/ @team" }

      it "assigns section as optional" do
        expect(rules.first.section).to have_attributes(name: "Optional", optional: true)
      end
    end

    context "with approvals required" do
      let(:content) { "[Security][3]\n/secrets/ @admin" }

      it "parses approval count" do
        expect(rules.first.section).to have_attributes(name: "Security", approvals_required: 3)
      end
    end

    context "with default owners on section header" do
      let(:content) { "[Infra] @default-infra\n/k8s/" }

      it "applies default owners to rules without explicit owners" do
        expect(rules.first).to have_attributes(owners: ["@default-infra"])
        expect(rules.first.section).to have_attributes(name: "Infra", default_owners: ["@default-infra"])
      end
    end

    context "with default owners overridden by rule owners" do
      let(:content) { "[Infra] @default-infra\n/k8s/ @k8s-team" }

      it "uses rule owners instead of defaults" do
        expect(rules.first).to have_attributes(owners: ["@k8s-team"])
        expect(rules.first.section.name).to eq("Infra")
      end
    end
  end

  describe "edge cases" do
    context "with empty content" do
      let(:content) { "" }

      it "returns empty array" do
        expect(rules).to eq([])
      end
    end

    context "with only comments" do
      let(:content) { "# comment 1\n# comment 2\n" }

      it "returns empty array" do
        expect(rules).to eq([])
      end
    end

    context "with only blank lines" do
      let(:content) { "\n\n\n" }

      it "returns empty array" do
        expect(rules).to eq([])
      end
    end

    context "with inline whitespace variations" do
      let(:content) { "  *.rb   @ruby-team   @backend  \n" }

      it "parses correctly despite extra whitespace" do
        expect(rules.first).to have_attributes(pattern: "*.rb", owners: ["@ruby-team", "@backend"])
      end
    end

    context "with exclusion without explicit owners" do
      let(:content) { "[API] @api-team\n!/vendor/" }

      it "applies section defaults to exclusion rules" do
        expect(rules.first).to have_attributes(
          pattern: "/vendor/",
          exclusion: true,
          owners: ["@api-team"]
        )
      end
    end

    context "with multiple sections in sequence" do
      let(:content) { "[A]\n/a/ @a-team\n[B]\n/b/ @b-team" }

      it "assigns correct sections to rules", :aggregate_failures do
        expect(rules[0].section.name).to eq("A")
        expect(rules[0].pattern).to eq("/a/")
        expect(rules[1].section.name).to eq("B")
        expect(rules[1].pattern).to eq("/b/")
      end
    end
  end

  describe "Rule data object" do
    let(:content) { "!/excluded/ @team" }

    it "supports exclusion? predicate" do
      expect(rules.first).to be_exclusion
    end
  end

  describe "Section data object" do
    it "parses all section attributes", :aggregate_failures do
      parser = described_class.new("^[Review][2] @lead @senior\n/src/ @dev")
      parsed_rules = parser.parse
      rule = parsed_rules.first

      expect(rule.section).to have_attributes(
        name: "Review",
        optional: true,
        approvals_required: 2,
        default_owners: ["@lead", "@senior"]
      )
      expect(rule.owners).to eq(["@dev"])
    end
  end
end
