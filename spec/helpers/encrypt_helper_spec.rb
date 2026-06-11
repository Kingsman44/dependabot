# frozen_string_literal: true

describe EncryptHelper do
  describe ".encrypt_deterministic / .decrypt_deterministic" do
    let(:plaintext) { '{"all_credentials":[{"type":"git_source","host":"gitlab.com","password":"glpat-secret"}]}' }

    it "roundtrips correctly" do
      encrypted = described_class.encrypt_deterministic(plaintext)
      expect(described_class.decrypt_deterministic(encrypted)).to eq(plaintext)
    end

    it "produces valid base64 output" do
      encrypted = described_class.encrypt_deterministic(plaintext)
      expect { Base64.strict_decode64(encrypted) }.not_to raise_error
    end

    it "produces output with correct byte layout (12 iv + ciphertext + 16 tag)" do
      encrypted = described_class.encrypt_deterministic(plaintext)
      raw = Base64.strict_decode64(encrypted)

      expect(raw.bytesize).to be >= 28 # 12 iv + 16 tag minimum
    end

    it "produces unique ciphertexts per call due to random IV" do
      a = described_class.encrypt_deterministic(plaintext)
      b = described_class.encrypt_deterministic(plaintext)

      expect(a).not_to eq(b)
    end

    it "fails to decrypt with tampered data" do
      encrypted = described_class.encrypt_deterministic(plaintext)
      raw = Base64.strict_decode64(encrypted)
      raw[15] = (raw[15].ord ^ 0xFF).chr
      tampered = Base64.strict_encode64(raw)

      expect { described_class.decrypt_deterministic(tampered) }.to raise_error(OpenSSL::Cipher::CipherError)
    end
  end

  describe ".encrypt / .decrypt" do
    it "roundtrips correctly" do
      plaintext = "test-value"
      encrypted = described_class.encrypt(plaintext)
      expect(described_class.decrypt(encrypted)).to eq(plaintext)
    end
  end
end
