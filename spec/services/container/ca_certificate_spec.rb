# frozen_string_literal: true

describe Container::CaCertificate do
  subject(:result) { described_class.call }

  it "returns an object with cert and key PEM strings" do
    expect(result.cert).to be_a(String)
    expect(result.key).to be_a(String)
  end

  it "generates a valid PEM-encoded X509 certificate" do
    cert = OpenSSL::X509::Certificate.new(result.cert)

    expect(cert).to be_a(OpenSSL::X509::Certificate)
  end

  it "generates a valid PEM-encoded RSA private key" do
    key = OpenSSL::PKey::RSA.new(result.key)

    expect(key).to be_a(OpenSSL::PKey::RSA)
    expect(key.private?).to be(true)
  end

  it "sets subject CN to Dependabot Proxy CA" do
    cert = OpenSSL::X509::Certificate.new(result.cert)

    expect(cert.subject.to_s).to eq("/CN=Dependabot Proxy CA")
  end

  it "is self-signed with matching subject and issuer" do
    cert = OpenSSL::X509::Certificate.new(result.cert)

    expect(cert.issuer.to_s).to eq(cert.subject.to_s)
  end

  it "marks the certificate as a CA with correct key usage" do
    cert = OpenSSL::X509::Certificate.new(result.cert)
    basic_constraints = cert.extensions.find { |e| e.oid == "basicConstraints" }
    key_usage = cert.extensions.find { |e| e.oid == "keyUsage" }

    expect(basic_constraints.value).to include("CA:TRUE")
    expect(key_usage.value).to include("Certificate Sign")
    expect(key_usage.value).to include("CRL Sign")
  end

  it "sets certificate validity to 1 day" do
    cert = OpenSSL::X509::Certificate.new(result.cert)
    validity_seconds = cert.not_after - cert.not_before

    expect(validity_seconds).to be_within(10).of(24 * 60 * 60)
  end

  it "generates a 2048-bit RSA key" do
    key = OpenSSL::PKey::RSA.new(result.key)

    expect(key.n.num_bits).to eq(2048)
  end

  it "produces a certificate signed by the generated key" do
    cert = OpenSSL::X509::Certificate.new(result.cert)
    key = OpenSSL::PKey::RSA.new(result.key)

    expect(cert.verify(key)).to be(true)
  end

  it "generates a fresh keypair per invocation" do
    other_result = described_class.call

    expect(result.cert).not_to eq(other_result.cert)
    expect(result.key).not_to eq(other_result.key)
  end
end
