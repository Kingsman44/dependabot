# frozen_string_literal: true

describe Gitlab::Vulnerabilities::IssueTemplate, epic: :services, feature: :gitlab do
  subject(:actual_template) do
    described_class.call(vulnerability: vulnerability.to_hash, manifest_file: "Gemfile.lock")
  end

  include_context "with dependabot helper"

  let(:expected_template) do
    <<~MARKDOWN
      ⚠️ `dependabot-gitlab` has detected security vulnerability in `Gemfile.lock` for `sinatra` but was unable to update it! ⚠️

      * https://github.com/advisories/GHSA-qp49-3pvw-x4m5

      | Package           | Severity | Affected versions | Patched versions | IDs                                    |
      |-------------------|----------|-------------------|------------------|----------------------------------------|
      | sinatra (bundler) | MODERATE | < 2.2.0           | 2.2.0            | `GHSA-qp49-3pvw-x4m5`,`CVE-2022-29970` |

      # Description
      Sinatra before 2.2.0 does not validate that the expanded path matches public_dir when serving static files.

      # References
      * https://nvd.nist.gov/vuln/detail/CVE-2022-29970
      * https://github.com/sinatra/sinatra/pull/1683/commits/462c3ca1db53ed3cfc394cf5948e9c948ad1c10e
      * https://github.com/skylightio/skylight-ruby/pull/294
      * https://github.com/advisories/GHSA-qp49-3pvw-x4m5
    MARKDOWN
  end

  it "renders vulnerability issue template" do
    expect(actual_template).to eq(expected_template)
  end
end
