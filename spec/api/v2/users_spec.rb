# frozen_string_literal: true

require_relative "../authenticated_endpoint"
require_relative "../paginated_endpoint"

describe "Users", :integration, type: :request do
  include_context "with api helper"

  api_prefix = "/api/v2/users" # rubocop:disable RSpec/LeakyLocalVariable

  describe api_prefix do
    let(:path) { api_prefix }

    context "get" do
      before do
        allow(User).to receive(:all).and_return(User.where(username: user.username))
      end

      it "lists registered users" do
        api_get(path)

        expect_status(200)
        expect_entity_response(Entities::User, [user])
      end

      context "with pagination" do
        let!(:second_user) { create(:user) }

        before do
          allow(User).to receive(:all).and_call_original
          allow(User).to receive(:all).and_wrap_original do |m|
            m.call.where(username: [user.username, second_user.username])
          end

          api_get(path)
        end

        it_behaves_like "paginated endpoint", { total: 2, total_pages: 1 }
      end
    end

    context "create" do
      let(:password) { "test-token" }
      let(:created_user) { User.find_by(username: new_user.username) }

      context "with new user" do
        let(:new_user) { build(:user, role: "viewer") }

        before do
          api_post(path, { username: new_user.username, password: new_user.password })
        end

        it_behaves_like "admin auth endpoint"

        it "creates user" do
          expect_status(201)
          expect_entity_response(Entities::User, new_user)
          expect(created_user.authenticate(new_user.password)).to be_truthy
        end
      end

      context "with existing user" do
        let(:user) { create(:user) }

        before do
          api_post(path, { username: user.username, password: "test" })
        end

        it_behaves_like "admin auth endpoint"

        it "returns user already exists error" do
          expect_status(409)
          expect_json(error: "User already exists")
        end
      end
    end
  end

  describe "#{api_prefix}/:username" do
    let(:user) { create(:user, role: "viewer") }
    let(:path) { "#{api_prefix}/#{user.username}" }

    context "get" do
      before do
        api_get(path)
      end

      context "with auth", :with_auth do
        let(:with_basic_auth) { true }

        context "when fetching self" do
          it "does not require admin role" do
            expect_status(200)
            expect_entity_response(Entities::User, user)
          end
        end

        context "when fetching another user" do
          let(:user) { create(:user, role: "admin") }
          let(:other_user) { create(:user, role: "viewer") }
          let(:path) { "#{api_prefix}/#{other_user.username}" }

          it_behaves_like "basic auth endpoint"

          it "requires admin role" do
            expect_status(200)
            expect_entity_response(Entities::User, other_user)
          end
        end
      end
    end

    context "update" do
      before do
        api_put(path, { password: "new_password" })
      end

      it_behaves_like "admin auth endpoint"

      it "updates user" do
        expect_status(200)
        expect(User.find_by(username: user.username).authenticate("new_password")).to be_truthy
      end
    end

    context "delete" do
      before do
        api_delete(path)
      end

      it_behaves_like "admin auth endpoint"

      it "deletes user" do
        expect_status(200)
        expect(User.where(username: user.username)).to be_empty
      end
    end
  end
end
