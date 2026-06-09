# frozen_string_literal: true

require "dependabot/updater/go_model_schema_builder"

RSpec.describe Dependabot::Updater::GoModelSchemaBuilder do
  let(:source) do
    <<~GO
      package model

      type Input struct {
        Job Job `json:"job" yaml:"job"`
      }

      type Job struct {
        PackageManager string `json:"package-manager" yaml:"package-manager"`
        Debug bool `json:"debug,omitempty" yaml:"debug,omitempty"`
        Source Source `json:"source" yaml:"source"`
        Dependencies []string `json:"dependencies,omitempty" yaml:"dependencies,omitempty"`
        DependencyGroupToRefresh *string `json:"dependency-group-to-refresh" yaml:"dependency-group-to-refresh"`
        Experiments Experiment `json:"experiments" yaml:"experiments"`
      }

      type Source struct {
        Directory string `json:"directory,omitempty" yaml:"directory,omitempty"`
      }

      type Experiment map[string]any
    GO
  end
  let(:builder) { described_class.call(source: source) }

  it "generates object schemas from Go struct JSON tags" do
    schema = builder.struct_schema("Job")

    expect(schema.dig("properties", "package-manager")).to eq("type" => "string")
    expect(schema.dig("properties", "debug")).to eq("type" => "boolean")
    expect(schema.dig("properties", "dependencies")).to eq(
      "type" => "array",
      "items" => { "type" => "string" }
    )
  end

  it "generates nested and nullable schemas" do
    schema = builder.struct_schema("Job")

    expect(schema.dig("properties", "source", "properties", "directory")).to eq("type" => "string")
    expect(schema.dig("properties", "dependency-group-to-refresh")).to eq("type" => %w[string null])
    expect(schema.dig("properties", "experiments")).to eq("type" => "object", "additionalProperties" => true)
  end
end
