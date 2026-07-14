# frozen_string_literal: true

describe Dependabot::DirectoryScope do
  describe ".from_config" do
    it "normalizes singular and plural configuration forms", :aggregate_failures do
      singular = described_class.from_config(directory: "/api")
      plural = described_class.from_config(directories: ["/api", "/web", "/api", nil])

      expect(singular.to_a).to eq(["/api"])
      expect(plural.to_a).to eq(["/api", "/web"])
    end
  end

  describe "matching" do
    subject(:scope) { described_class.new(["/apps/*", "/shared"]) }

    it "compares scope without treating order as identity" do
      expect(described_class.new(["/api", "/web"]).same?(["/web", "/api"])).to be(true)
    end

    it "checks configured glob coverage", :aggregate_failures do
      expect(scope.covers?(["/apps/api", "/shared"])).to be(true)
      expect(scope.covers?(["/docs"])).to be(false)
    end

    it "checks concrete overlap", :aggregate_failures do
      expect(described_class.new(["/api", "/web"]).overlaps?(["/web", "/docs"])).to be(true)
      expect(described_class.new(["/api"]).overlaps?(["/web"])).to be(false)
    end
  end
end
