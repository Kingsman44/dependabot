# frozen_string_literal: true

require "dependabot/updater/schema_validator"

RSpec.describe Dependabot::Updater::SchemaValidator do
  let(:schema) do
    {
      "type" => "object",
      "required" => ["name"],
      "properties" => { "name" => { "type" => "string" } },
      "additionalProperties" => false
    }
  end

  it "returns success for a matching payload" do
    result = described_class.call(schema: schema, payload: { "name" => "rails" })

    expect(result).to be_success
  end

  it "returns readable errors for invalid payloads" do
    result = described_class.call(schema: schema, payload: {})

    expect(result).to be_failure
    expect(result.error_message).to include("name")
  end
end
