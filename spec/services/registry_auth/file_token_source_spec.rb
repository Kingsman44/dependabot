# frozen_string_literal: true

require "tempfile"

describe RegistryAuth::FileTokenSource do
  it "reads the current contents of the assertion file on every call" do
    Tempfile.create do |file|
      file.write("first-assertion")
      file.flush
      source = described_class.new(path: file.path)
      expect(source.call).to eq("first-assertion")
      File.write(file.path, "rotated-assertion")
      expect(source.call).to eq("rotated-assertion")
    end
  end

  it "reports a missing token explicitly" do
    expect { described_class.call(path: "/missing/oidc-token") }
      .to raise_error(RegistryAuth::TokenSourceError, /unavailable/)
  end

  {
    "empty assertion" => " \n",
    "oversized assertion" => "assertion".ljust(RegistryAuth::FileTokenSource::MAX_TOKEN_SIZE + 1),
    "invalid UTF-8" => "\xFF".b
  }.each do |description, contents|
    it "rejects an #{description} explicitly" do
      Tempfile.create do |file|
        file.binmode
        file.write(contents)
        file.flush

        expect { described_class.call(path: file.path) }.to raise_error(RegistryAuth::TokenSourceError)
      end
    end
  end
end
