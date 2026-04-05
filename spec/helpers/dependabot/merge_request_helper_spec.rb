# frozen_string_literal: true

describe Dependabot::MergeRequestHelper do
  subject(:helper) { Class.new { include Dependabot::MergeRequestHelper }.new }

  describe "#dependency_title_match?" do
    context "with single dependency in root directory" do
      it "matches title with dependency name followed by space" do
        expect(helper.dependency_title_match?("Bump config from 1.0.0 to 2.0.0", "config", "/")).to be(true)
      end

      it "matches title with dependency name at end of string" do
        expect(helper.dependency_title_match?("Bump config", "config", "/")).to be(true)
      end

      it "matches case-insensitive bump prefix" do
        expect(helper.dependency_title_match?("bump config from 1.0.0 to 2.0.0", "config", "/")).to be(true)
      end

      it "does not match similar but different dependency name" do
        expect(helper.dependency_title_match?("Bump config-extra from 1.0.0 to 2.0.0", "config", "/")).to be(false)
      end

      it "does not match dependency name as substring" do
        expect(helper.dependency_title_match?("Bump next-auth from 1.0.0 to 2.0.0", "next", "/")).to be(false)
      end

      it "does not match unrelated title" do
        expect(helper.dependency_title_match?("Fix broken tests", "config", "/")).to be(false)
      end
    end

    context "with grouped dependencies" do
      it "matches dependency followed by comma in grouped title" do
        expect(helper.dependency_title_match?(
                 "Bump config, other-dep and another-dep in /", "config", "/"
               )).to be(true)
      end

      it "matches dependency with space separator in grouped title" do
        expect(helper.dependency_title_match?(
                 "Bump next, next-auth and next-intl in /", "next", "/"
               )).to be(true)
      end

      it "does not false-match similar names in grouped title" do
        expect(helper.dependency_title_match?(
                 "Bump next-auth, next-intl in /", "next", "/"
               )).to be(false)
      end
    end

    context "with non-root directory" do
      it "matches title with directory suffix" do
        expect(helper.dependency_title_match?(
                 "Bump config from 1.0.0 to 2.0.0 in /apps/web", "config", "/apps/web"
               )).to be(true)
      end

      it "does not match title without directory suffix" do
        expect(helper.dependency_title_match?(
                 "Bump config from 1.0.0 to 2.0.0", "config", "/apps/web"
               )).to be(false)
      end

      it "does not match title with wrong directory" do
        expect(helper.dependency_title_match?(
                 "Bump config from 1.0.0 to 2.0.0 in /apps/api", "config", "/apps/web"
               )).to be(false)
      end

      it "matches grouped dependencies with directory suffix" do
        expect(helper.dependency_title_match?(
                 "Bump config, other-dep and another-dep in /apps/web", "config", "/apps/web"
               )).to be(true)
      end
    end

    context "with security prefix in title" do
      it "matches title with security prefix" do
        expect(helper.dependency_title_match?(
                 "chore/security(deps): [security] bump config, other-dep in /", "config", "/"
               )).to be(true)
      end
    end
  end
end
